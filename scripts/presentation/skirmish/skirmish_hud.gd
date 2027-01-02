class_name SkirmishHud
extends CanvasLayer
## Skirmish HUD: status HUD (resources, minimap, toast, restore hint, result
## overlay) plus ONE integrated paged CommandMenu docked in the minimap band.
## Presentation only: the HUD emits intent signals and SkirmishMatch forwards
## them to the authoritative world. Logic lives in focused hud_* / hud3_*
## helpers; this script is the scene contract, state holder and public facade.

signal build_button_pressed(building_id: StringName)
signal train_button_pressed(unit_id: StringName)
signal drill_button_pressed(building_entity_id: int, unit_id: StringName)
signal specialize_button_pressed(specialization_id: StringName)
signal focus_button_pressed()
signal hud_visibility_changed(visible: bool)
## Legacy intent signal kept for SkirmishMatch wiring; no on-screen toggle
## button emits it anymore (H / F10 use the `toggle_hud` input action).
signal hud_toggle_button_pressed()
signal research_requested(tech_id: StringName)
signal age_advance_requested()
signal upgrade_requested(building_entity_id: int)
## Fired alongside [signal upgrade_requested] with the chosen option's target
## building id so the match can route multi-option conversions (walls to gates
## or towers). Empty [param target_id] means "primary option".
signal upgrade_option_requested(building_entity_id: int, target_id: StringName)
## Cancel / refund / repair lifecycle intents (world stays authoritative).
signal cancel_construction_requested(building_entity_id: int)
signal cancel_production_requested(building_entity_id: int, index: int)
signal cancel_research_requested(tech_id: StringName)
signal cancel_upgrade_requested(building_entity_id: int)
signal repair_requested(building_entity_id: int)
## Emitted when the Town Center Hero tab's recall tile is pressed. The match
## forwards it to the authoritative world (which validates and deducts cost).
signal hero_recall_requested()
## Emitted when the Garrison tab tile on an own Town Center / defensive tower
## is pressed; empty ids would target all own hosts (tile always sends its host).
signal garrison_alarm_requested(building_ids: Array[int])
## Emitted when a Hero tab skill tile is pressed with the skill's ability id.
signal hero_skill_requested(ability_id: StringName)
signal research_panel_toggled(open: bool)
signal combat_log_toggled(open: bool)
signal menu_requested()
## Rich result overlay intents (Rematch / Return to Menu buttons).
signal result_rematch_requested()
signal result_menu_requested()
signal chat_message_submitted(channel: StringName, text: String)
## Fired when the Help Codex overlay opens (true) or closes (false) from the HUD.
signal help_toggled(open: bool)
## Fired when the full-screen inspect overlay opens (true) or closes (false).
signal inspect_toggled(open: bool)
## Command-layer intents (orders tab + queue strip; match/world stays authoritative).
signal order_mode_requested(mode: StringName)
signal formation_selected(formation: StringName)
signal stance_selected(stance: StringName)
signal order_stop_requested()
signal ship_unload_requested(ship_entity_id: int)
signal garrison_release_requested(building_entity_id: int)
signal queue_cancel_index_requested(index: int)
signal queue_cancel_last_requested()
signal queue_clear_requested()

const HUD_ONBOARDING_HINT_SCRIPT = preload("res://scripts/presentation/skirmish/hud_onboarding_hint.gd")
const HUD_INSPECT_TARGETS_SCRIPT = preload("res://scripts/presentation/skirmish/hud_inspect_targets.gd")
const HUD_DEFINITION_RULES_SCRIPT = preload("res://scripts/presentation/skirmish/hud_definition_rules.gd")
const HUD_INPUT_GUARD_SCRIPT = preload("res://scripts/presentation/skirmish/hud_input_guard.gd")
const HUD_RESOURCE_INSIGHTS_SCRIPT = preload("res://scripts/presentation/skirmish/hud_resource_insights.gd")
const HUD_MENU_STATE_SCRIPT = preload("res://scripts/presentation/skirmish/hud_menu_state.gd")
const HUD_MENU_VIEWS_SCRIPT = preload("res://scripts/presentation/skirmish/hud_menu_views.gd")
const HUD_MENU_BUILDING_VIEW_SCRIPT = preload("res://scripts/presentation/skirmish/hud_menu_building_view.gd")
const HUD_UPGRADE_STATE_SCRIPT = preload("res://scripts/presentation/skirmish/hud_upgrade_state.gd")
const HUD_HERO_VIEW_SCRIPT = preload("res://scripts/presentation/skirmish/hud_hero_view.gd")
const HUD_DEFINITION_GLUE_SCRIPT = preload("res://scripts/presentation/skirmish/hud_definition_glue.gd")
const HUD_CHAT_PANEL_SCRIPT = preload("res://scripts/presentation/skirmish/hud_chat_panel.gd")
const HUD_MENU_HANDLERS_SCRIPT = preload("res://scripts/presentation/skirmish/hud_menu_handlers.gd")
const HUD_RESULT_OVERLAY_SCRIPT = preload("res://scripts/presentation/skirmish/hud_result_overlay.gd")
const HUD_COMMAND_LAYER_SCRIPT = preload("res://scripts/presentation/skirmish/hud_command_layer.gd")
const HUD_OVERLAYS_SCRIPT = preload("res://scripts/presentation/skirmish/hud_overlays.gd")
const HUD_SELECTION_VIEW_SCRIPT = preload("res://scripts/presentation/skirmish/hud_selection_view.gd")
const HUD_RESOURCE_VIEW_SCRIPT = preload("res://scripts/presentation/skirmish/hud_resource_view.gd")
const HUD3_LAYOUT_SCRIPT = preload("res://scripts/presentation/skirmish/hud3_layout.gd")
const HUD3_INPUT_SCRIPT = preload("res://scripts/presentation/skirmish/hud3_input.gd")
const HUD3_VISIBILITY_SCRIPT = preload("res://scripts/presentation/skirmish/hud3_visibility.gd")
const HUD3_STATE_UPDATES_SCRIPT = preload("res://scripts/presentation/skirmish/hud3_state_updates.gd")
const HUD3_COMMANDS_SCRIPT = preload("res://scripts/presentation/skirmish/hud3_commands.gd")
const HUD3_QUERIES_SCRIPT = preload("res://scripts/presentation/skirmish/hud3_queries.gd")
const HUD3_SETUP_SCRIPT = preload("res://scripts/presentation/skirmish/hud3_setup.gd")
const HELP_OVERLAY_SCENE_PATH: String = "res://scenes/ui/help_overlay.tscn"
const ONBOARDING_HINT_WIDTH: float = 660.0
const ONBOARDING_HINT_BOTTOM_OFFSET: float = 254.0
const ONBOARDING_HINT_FADE_SECONDS: float = 0.18
const DEFAULT_MAP_SUBTITLE: String = "Test Valley #317 | Aurelith vs Ironvale | Skirmish"
const MAX_COMBAT_LOG_ENTRIES: int = 8
const FEEDBACK_DURATION_SECONDS: float = 4.0
const REDUCED_MOTION_TOAST_SECONDS: float = 2.0
const UNDER_ATTACK_TOAST_SECONDS: float = 3.0
const UNDER_ATTACK_REDUCED_SECONDS: float = 1.6
const QUEUE_STRIP_HEIGHT: float = 34.0
const QUEUE_STRIP_GAP: float = 6.0
const NO_SELECTION_TITLE: String = "No selection"
const NO_SELECTION_STATUS: String = "LMB: select · drag: box-select · RMB: order"
const HUD_HIDDEN_HINT_TEXT: String = "HUD hidden — H / F10 to show"
const FOCUS_BUTTON_TEXT: String = "Focus selection (Space)"
const DEFAULT_BOTTOM_BAND_HEIGHT: float = 216.0
const DEFAULT_BOTTOM_MARGIN: float = 20.0
const BAND_GAP: float = 10.0
const RESOURCE_COLUMN_WIDTH: float = 168.0
const IDLE_BUTTON_HEIGHT: float = 32.0
const IDLE_BUTTON_GAP: float = 6.0
const TOOLTIP_GAP: float = 8.0
const RESOURCE_INSIGHTS_INTERVAL: float = 0.5
const OBJECTIVE_TEXT: String = "Destroy enemy Town Center"
const MENU_BUTTON_TEXT: String = "Menu"
const MENU_BUTTON_TOOLTIP: String = "Menu (Esc)"
const CHAT_PLACEHOLDER: String = "Message all"
const CHAT_UNAVAILABLE_PLACEHOLDER: String = "Chat unavailable"
const CHAT_INPUT_TOOLTIP: String = "Message all — Enter to send, Esc to cancel"
const CHAT_SEND_BUTTON_TEXT: String = "Send"
const CHAT_SEND_BUTTON_TOOLTIP: String = "Send message (Enter)"
const CHAT_LOG_BUTTON_TEXT: String = "Chat"
const CHAT_LOG_BUTTON_TOOLTIP: String = "Toggle chat log"
const CHAT_SYSTEM_LINE: String = "Local skirmish chat. AI opponents do not reply."
const LOCAL_PLAYER_NAME: String = "Player"
const TOP_RIGHT_BAR_WIDTH: float = 400.0
const CHAT_PANEL_WIDTH: float = 380.0
const CHAT_PANEL_MIN_HEIGHT: float = 112.0
const CHAT_PANEL_MAX_HEIGHT: float = 240.0
const CHAT_PANEL_BASE_HEIGHT: float = 78.0
const CHAT_PANEL_LINE_HEIGHT: float = 18.0
const CHAT_PANEL_NOTICE_HEIGHT: float = 18.0
const CHAT_PANEL_GAP: float = 8.0
const RESOURCE_ROW_LABELS: Dictionary = {
	&"wood": "Wood",
	&"stone": "Stone",
	&"gold": "Gold",
	&"food": "Food",
}
const CONTROLS_ROWS_PER_PAGE: int = 4
const TOAST_NORMAL_TEXT := Color(0.949, 0.863, 0.596, 1.0)
const TOAST_ERROR_TEXT := Color(1.0, 0.655, 0.596, 1.0)
const RESULT_WIN_COLOR := Color(0.843, 0.871, 0.506, 1.0)
const RESULT_LOSS_COLOR := Color(0.902, 0.361, 0.318, 1.0)
const RESULT_DRAW_COLOR := Color(0.949, 0.855, 0.6, 1.0)
const COMBAT_LOG_CATEGORY_COLORS: Dictionary = {
	&"combat": Color(0.95, 0.62, 0.45, 1.0),
	&"building": Color(0.86, 0.82, 0.58, 1.0),
	&"economy": Color(0.72, 0.86, 0.55, 1.0),
	&"age": Color(0.72, 0.74, 0.95, 1.0),
	&"research": Color(0.66, 0.82, 0.95, 1.0),
	&"general": Color(0.80, 0.84, 0.88, 1.0),
}
const COMBAT_LOG_CATEGORY_ICONS: Dictionary = {
	&"combat": &"action.stop",
	&"building": &"action.build",
	&"economy": &"resource.wood",
	&"age": &"age.outpost",
	&"research": &"action.research",
	&"general": &"action.log",
}
const CONTROLS_HELP_ROWS: Array[Dictionary] = [
	{"key": "LMB", "icon": &"action.focus", "text": "Select / command", "tooltip": "Left-click: select a unit, building or resource node. Right-click: move or attack."},
	{"key": "Shift", "icon": &"action.train", "text": "Add / queue", "tooltip": "Shift+click or Shift+drag adds to the selection and queues orders."},
	{"key": "A", "icon": &"action.stop", "text": "Attack-move", "tooltip": "Attack-move: advance and engage enemies on the way."},
	{"key": "S", "icon": &"action.stop", "text": "Stop", "tooltip": "Stop the current order."},
	{"key": "Esc", "icon": &"action.close", "text": "Cancel / Esc — Menu", "tooltip": "Cancel placement or close the open panel; otherwise opens the pause menu."},
	{"key": "R", "icon": &"action.prev", "text": "Restart match", "tooltip": "Restart the skirmish after the match ends."},
	{"key": "Drag", "icon": &"action.focus", "text": "Box select", "tooltip": "Drag a box to select your units."},
	{"key": "Space", "icon": &"action.focus", "text": "Focus selection", "tooltip": "Center the camera on the current selection."},
	{"key": "H / F10", "icon": &"action.hud_toggle", "text": "Toggle HUD", "tooltip": "Hide or restore the HUD (H or F10)."},
	{"key": "Wheel", "icon": &"action.next", "text": "Menu pages / zoom", "tooltip": "Mouse wheel over the command menu flips pages; over the world it zooms the camera."},
]

@onready var _root: Control = $Root
@onready var _match_strip: PanelContainer = %MatchStrip
@onready var _objective_kicker: Label = %ObjectiveKicker
@onready var _objective_label: Label = %ObjectiveLabel
@onready var _top_right_bar: HBoxContainer = %TopRightBar
@onready var _menu_button: Button = %MenuButton
@onready var _chat_box: PanelContainer = %ChatBox
@onready var _chat_glyph: TextureRect = %ChatGlyph
@onready var _chat_input: LineEdit = %ChatInput
@onready var _chat_send_button: Button = %ChatSendButton
@onready var _chat_log_button: Button = %ChatLogButton
@onready var _chat_unread_badge: Label = %ChatUnreadBadge
@onready var _feedback_toast: PanelContainer = %FeedbackToast
@onready var _feedback_label: Label = %FeedbackLabel
@onready var _command_menu: SkirmishCommandMenu = %CommandMenu
@onready var _minimap: SkirmishMinimap = %Minimap
@onready var _territory_panel: TerritoryHudPanel = %TerritoryPanel
@onready var _result_overlay: Control = %ResultOverlay
@onready var _result_title_label: Label = %ResultTitleLabel
@onready var _result_message_label: Label = %ResultMessageLabel
@onready var _result_prompt_label: Label = %ResultPromptLabel
@onready var _result_details: MatchResultPanel = %ResultDetails
@onready var _hud_hidden_hint: PanelContainer = %HudHiddenHint
@onready var _hud_hidden_hint_label: Label = %HudHiddenHintLabel
@onready var _resource_column: PanelContainer = %ResourceColumn
@onready var _column_wood_icon: TextureRect = %ColumnWoodIcon
@onready var _column_stone_icon: TextureRect = %ColumnStoneIcon
@onready var _column_gold_icon: TextureRect = %ColumnGoldIcon
@onready var _column_food_icon: TextureRect = %ColumnFoodIcon
@onready var _column_wood_value: Label = %ColumnWoodValue
@onready var _column_stone_value: Label = %ColumnStoneValue
@onready var _column_gold_value: Label = %ColumnGoldValue
@onready var _column_food_value: Label = %ColumnFoodValue
@onready var _column_population_icon: TextureRect = %ColumnPopulationIcon
@onready var _column_population_value: Label = %ColumnPopulationValue
@onready var _resource_row_wood: HBoxContainer = %ResourceRowWood
@onready var _resource_row_stone: HBoxContainer = %ResourceRowStone
@onready var _resource_row_gold: HBoxContainer = %ResourceRowGold
@onready var _resource_row_food: HBoxContainer = %ResourceRowFood
@onready var _idle_workers_button: Button = %IdleWorkersButton
@onready var _resource_tooltip: PanelContainer = %ResourceTooltip
@onready var _resource_tooltip_label: Label = %ResourceTooltipLabel

## Public switch: tests or callers can disable first-match hints for a HUD.
var onboarding_hints_enabled: bool = true

var _help_overlay: HelpOverlay = null
var _help_paused_tree: bool = false
var _inspect_overlay: InspectOverlay = null
var _inspect_paused_tree: bool = false
var _inspect_target: Dictionary = {}
var _onboarding_hints: HUD_ONBOARDING_HINT_SCRIPT = HUD_ONBOARDING_HINT_SCRIPT.new()
var _world: Node3D = null
var _building_thumbnails: IconThumbnailCache = null
var _hud_visible: bool = true
var _ai_only_view: bool = false
var _hero_mode_hud_active: bool = false
var _input_blocked: bool = false
var _controls_visible: bool = false
var _map_name_text: String = DEFAULT_MAP_SUBTITLE
var _wood_value: int = 0
var _stone_value: int = 0
var _gold_value: int = 0
var _food_value: int = 0
var _population_used: int = 0
var _population_cap: int = 0
var _resource_text: String = "Wood 0    Stone 0    Gold 0"
var _population_text: String = "Population 0 / 0"
var _selection_present: bool = false
var _selection_ctx: Dictionary = {}
var _selection_title: String = NO_SELECTION_TITLE
var _selection_health: String = ""
var _selection_status: String = NO_SELECTION_STATUS
var _selection_chips: Array = []
var _selection_overflow: int = 0
var _demolish_refresh_accumulator: float = 0.0
var _demolish_refresh_signature: String = ""
var _build_menu_available: bool = false
var _build_mode_id: StringName = &""
var _build_hint_text: String = ""
var _context_hint_text: String = ""
var _spec_options: Array[Dictionary] = []
var _drill_options: Array[Dictionary] = []
var _train_building: Variant = null
var _train_ids: Array[StringName] = []
var _train_queue: Array = []
var _train_progress: float = 0.0
var _train_queue_text: String = "Queue empty"
var _research_entries: Array[Dictionary] = []
var _research_active_id: StringName = &""
var _research_active_name: String = ""
var _research_active_progress: float = 0.0
var _research_active_remaining: float = 0.0
var _current_age_id: StringName = &"age.outpost"
var _current_age_name: String = "Outpost Age"
var _next_age_id: StringName = &""
var _next_age_name: String = ""
var _age_advancing: bool = false
var _age_progress: float = 0.0
var _age_remaining: float = 0.0
var _age_cost_text: String = ""
var _age_cost: Dictionary = {}
var _age_block_text: String = ""
var _age_can_advance: bool = false
var _age_advance_visible: bool = true
var _upgrade_visible: bool = false
var _upgrade_entity_id: int = 0
var _upgrade_text: String = "Upgrade"
var _upgrade_target_name: String = "Upgrade"
var _upgrade_cost: Dictionary = {}
var _upgrade_tooltip: String = ""
var _upgrade_reason: String = ""
var _upgrade_upgrading: bool = false
var _upgrade_progress: float = 0.0
var _upgrade_options: Array[Dictionary] = []
var _upgrade_active_target_id: StringName = &""
var _upgrade_tile_options: Dictionary = {}
var _combat_log_open: bool = false
var _combat_log_entry_texts: Array[String] = []
var _combat_log_entry_categories: Array[StringName] = []
var _feedback_text: String = ""
var _feedback_is_error: bool = false
var _feedback_sequence: int = 0
var _result_visible: bool = false
var _result_title: String = ""
var _result_message: String = ""
var _result_prompt_text: String = SkirmishHudFormat.RESULT_PROMPT_TEXT
var _result_rich: bool = false
var _result_view: Dictionary = {}
var _toast_normal_style: StyleBox = null
var _toast_error_style: StyleBox = null
var _result_cue_label: Label = null
var _active_tab: StringName = &""
var _menu_context_key: String = ""
var _resource_insights: HUD_RESOURCE_INSIGHTS_SCRIPT = HUD_RESOURCE_INSIGHTS_SCRIPT.new()
var _resource_event_bridge: HudResourceEventBridge = HudResourceEventBridge.new()
var _local_player_id: int = 1
var _hero_skill_refresh_signature: String = ""
var _input_controller: Object = null
var _resource_rows: Dictionary = {}
var _chat_panel: ChatPanel = null
var _chat_client: Object = null
var _chat_local_slot: int = 1
var _chat_local_team_id: int = 0
var _chat_local_name: String = LOCAL_PLAYER_NAME
var _chat_team_available: bool = false
var _chat_unread_count: int = 0
var _order_queue_strip: OrderQueueStrip = null
var _production_queue_strip: ProductionQueueStrip = null
var _production_queue_building_id: int = 0
var _world_event_banner: HudWorldEventBanner = null
var _under_attack_toast: PanelContainer = null
var _under_attack_label: Label = null
var _under_attack_text: String = ""
var _under_attack_remaining: float = 0.0
var _under_attack_position: Vector3 = Vector3.ZERO
var _under_attack_severity: StringName = &"unit"
var _current_formation: StringName = &""
var _menu_batch_depth: int = 0
var _menu_batch_dirty: bool = false
var _age_status_signature: String = ""
var _research_snapshot_signature: String = ""
var _order_queue_signature: String = ""
var _menu_applied_signature: String = ""
var _menu_has_applied: bool = false
var _resource_view_helper: HUD_RESOURCE_VIEW_SCRIPT = null
var _selection_view_helper: HUD_SELECTION_VIEW_SCRIPT = null
var _overlays_helper: HUD_OVERLAYS_SCRIPT = null
var _command_layer_helper: HUD_COMMAND_LAYER_SCRIPT = null
var _result_overlay_helper: HUD_RESULT_OVERLAY_SCRIPT = null
var _menu_handlers_helper: HUD_MENU_HANDLERS_SCRIPT = null
var _chat_panel_helper: HUD_CHAT_PANEL_SCRIPT = null
var _definition_glue_helper: HUD_DEFINITION_GLUE_SCRIPT = null
var _hero_view_helper: HUD_HERO_VIEW_SCRIPT = null
var _upgrade_state_helper: HUD_UPGRADE_STATE_SCRIPT = null
var _menu_building_view_helper: HUD_MENU_BUILDING_VIEW_SCRIPT = null
var _menu_views_helper: HUD_MENU_VIEWS_SCRIPT = null
var _menu_state_helper: HUD_MENU_STATE_SCRIPT = null
var _layout_helper: HUD3_LAYOUT_SCRIPT = null
var _input_glue_helper: HUD3_INPUT_SCRIPT = null
var _visibility_helper: HUD3_VISIBILITY_SCRIPT = null
var _state_updates_helper: HUD3_STATE_UPDATES_SCRIPT = null
var _commands_helper: HUD3_COMMANDS_SCRIPT = null
var _queries_helper: HUD3_QUERIES_SCRIPT = null
var _setup_helper: HUD3_SETUP_SCRIPT = null

func _menu_state() -> HUD_MENU_STATE_SCRIPT:
	if _menu_state_helper == null:
		_menu_state_helper = HUD_MENU_STATE_SCRIPT.new(self)
	return _menu_state_helper

func _menu_views() -> HUD_MENU_VIEWS_SCRIPT:
	if _menu_views_helper == null:
		_menu_views_helper = HUD_MENU_VIEWS_SCRIPT.new(self)
	return _menu_views_helper

func _menu_building_view() -> HUD_MENU_BUILDING_VIEW_SCRIPT:
	if _menu_building_view_helper == null:
		_menu_building_view_helper = HUD_MENU_BUILDING_VIEW_SCRIPT.new(self)
	return _menu_building_view_helper

func _upgrade_state() -> HUD_UPGRADE_STATE_SCRIPT:
	if _upgrade_state_helper == null:
		_upgrade_state_helper = HUD_UPGRADE_STATE_SCRIPT.new(self)
	return _upgrade_state_helper

func _hero_view() -> HUD_HERO_VIEW_SCRIPT:
	if _hero_view_helper == null:
		_hero_view_helper = HUD_HERO_VIEW_SCRIPT.new(self)
	return _hero_view_helper

func _definition_glue() -> HUD_DEFINITION_GLUE_SCRIPT:
	if _definition_glue_helper == null:
		_definition_glue_helper = HUD_DEFINITION_GLUE_SCRIPT.new(self)
	return _definition_glue_helper

func _chat_panel_api() -> HUD_CHAT_PANEL_SCRIPT:
	if _chat_panel_helper == null:
		_chat_panel_helper = HUD_CHAT_PANEL_SCRIPT.new(self)
	return _chat_panel_helper

func _menu_handlers() -> HUD_MENU_HANDLERS_SCRIPT:
	if _menu_handlers_helper == null:
		_menu_handlers_helper = HUD_MENU_HANDLERS_SCRIPT.new(self)
	return _menu_handlers_helper

func _result_overlay_api() -> HUD_RESULT_OVERLAY_SCRIPT:
	if _result_overlay_helper == null:
		_result_overlay_helper = HUD_RESULT_OVERLAY_SCRIPT.new(self)
	return _result_overlay_helper

func _command_layer() -> HUD_COMMAND_LAYER_SCRIPT:
	if _command_layer_helper == null:
		_command_layer_helper = HUD_COMMAND_LAYER_SCRIPT.new(self)
	return _command_layer_helper

func _overlays() -> HUD_OVERLAYS_SCRIPT:
	if _overlays_helper == null:
		_overlays_helper = HUD_OVERLAYS_SCRIPT.new(self)
	return _overlays_helper

func _selection_view() -> HUD_SELECTION_VIEW_SCRIPT:
	if _selection_view_helper == null:
		_selection_view_helper = HUD_SELECTION_VIEW_SCRIPT.new(self)
	return _selection_view_helper

func _resource_view() -> HUD_RESOURCE_VIEW_SCRIPT:
	if _resource_view_helper == null:
		_resource_view_helper = HUD_RESOURCE_VIEW_SCRIPT.new(self)
	return _resource_view_helper

func _layout() -> HUD3_LAYOUT_SCRIPT:
	if _layout_helper == null:
		_layout_helper = HUD3_LAYOUT_SCRIPT.new(self)
	return _layout_helper

func _input_glue() -> HUD3_INPUT_SCRIPT:
	if _input_glue_helper == null:
		_input_glue_helper = HUD3_INPUT_SCRIPT.new(self)
	return _input_glue_helper

func _visibility() -> HUD3_VISIBILITY_SCRIPT:
	if _visibility_helper == null:
		_visibility_helper = HUD3_VISIBILITY_SCRIPT.new(self)
	return _visibility_helper

func _state_updates() -> HUD3_STATE_UPDATES_SCRIPT:
	if _state_updates_helper == null:
		_state_updates_helper = HUD3_STATE_UPDATES_SCRIPT.new(self)
	return _state_updates_helper

func _commands() -> HUD3_COMMANDS_SCRIPT:
	if _commands_helper == null:
		_commands_helper = HUD3_COMMANDS_SCRIPT.new(self)
	return _commands_helper

func _queries() -> HUD3_QUERIES_SCRIPT:
	if _queries_helper == null:
		_queries_helper = HUD3_QUERIES_SCRIPT.new(self)
	return _queries_helper

func _setup() -> HUD3_SETUP_SCRIPT:
	if _setup_helper == null:
		_setup_helper = HUD3_SETUP_SCRIPT.new(self)
	return _setup_helper

func _enter_tree() -> void:
	# Lets background icon prewarm suspend offscreen SubViewport captures while a
	# live match HUD is active (see BuildingThumbnailCache.suspend_when_live_match).
	add_to_group(&"skirmish_hud_active")

func _ready() -> void: _setup().ready()
func configure(world: Node3D) -> void:
	_setup().configure(world)
func get_building_thumbnail_cache() -> BuildingThumbnailCache: return _building_thumbnails
func _setup_resource_column() -> void: _resource_view()._setup_resource_column()
func _input(event: InputEvent) -> void: _input_glue().handle_input(event)
func _make_toast_style() -> StyleBox: return _setup().make_toast_style()
func _preload_building_thumbnails() -> void: _setup().preload_building_thumbnails()

func _process(delta: float) -> void:
	if _world_event_banner != null:
		_world_event_banner.advance(delta)
	if not is_node_ready() or bool(_ai_only_view):
		return
	advance_under_attack_alert(delta)
	if _result_visible and _result_prompt_label != null:
		var prompt_visible: bool = not ControllerHintBar.is_gamepad_last_input()
		if _result_prompt_label.visible != prompt_visible:
			_result_prompt_label.visible = prompt_visible
	# Insights only drive visible HUD widgets; skip the scattered world/unit
	# scans while hidden, paused, in hero mode or behind the result overlay.
	if not _hud_visible or _result_visible or _hero_mode_hud_active or _input_blocked:
		return
	var interval: float = RESOURCE_INSIGHTS_INTERVAL
	if not _selection_present and _resource_insights.get_idle_worker_count() <= 0:
		# Signal bridge refreshes on worker/economy events; the fallback scan
		# only catches rare depletion-idle transitions, so keep it slow.
		interval = maxf(RESOURCE_INSIGHTS_INTERVAL, 2.0)
	if _resource_insights.advance(delta, interval):
		refresh_resource_insights()
	if bool(_selection_ctx.get("has_own_worker", false)) and _has_world_method(&"get_demolish_summary"):
		_demolish_refresh_accumulator += delta
		if _demolish_refresh_accumulator >= 0.2:
			_demolish_refresh_accumulator = 0.0
			var demolish_sig: String = "%s|%s" % [
				str(_world_call(&"has_demolishable_buildings", [])),
				str(_world_call(&"get_demolish_summary", [_local_player_id])),
			]
			if demolish_sig != _demolish_refresh_signature:
				_demolish_refresh_signature = demolish_sig
				_on_menu_dirty()

func _exit_tree() -> void:
	_overlays()._release_help_pause()
	_overlays()._release_inspect_pause()
	_onboarding_hints.kill_tween()
	_resource_event_bridge.dispose()
	if _world_event_banner != null:
		_world_event_banner.dispose()

# --- Layout ------------------------------------------------------------------
func get_viewport_size() -> Vector2:
	return _layout().viewport_size()
func get_bottom_band_metrics() -> Dictionary:
	return _layout().bottom_band_metrics()
func _apply_bottom_band_layout() -> void: _layout().apply_bottom_band_layout()
func _apply_top_band_layout() -> void: _layout().apply_top_band_layout()

# --- Map / resources / population --------------------------------------------
func set_map_name(map_name: String) -> void:
	_map_name_text = map_name if not map_name.strip_edges().is_empty() else DEFAULT_MAP_SUBTITLE
func set_map_subtitle(map_name: String) -> void:
	set_map_name(map_name)
func get_map_name() -> String: return _map_name_text
func update_resources(wood: int, stone: int, gold: int, food: int = -1) -> void:
	_resource_view().update_resources(wood, stone, gold, food)
func update_food(food: int) -> void:
	_resource_view().update_food(food)
func get_food_value() -> int: return _food_value
func update_population(used: int, cap: int) -> void:
	_resource_view().update_population(used, cap)
func _apply_resource_view() -> void: _resource_view()._apply_resource_view()
func _resource_value_for(kind: StringName) -> int: return _resource_view()._resource_value_for(kind)
func _apply_population_view() -> void: _resource_view()._apply_population_view()
func get_resource_text() -> String: return _resource_text
func get_population_text() -> String: return _population_text
func get_resource_icon_texture(resource_key: StringName) -> Texture2D:
	return SkirmishHudIcons.get_icon(StringName("resource.%s" % String(resource_key)))
func get_resource_icons() -> Dictionary:
	return _queries().resource_icons()

# --- HUD visibility / controls toggles ---------------------------------------
func set_hud_visible(visible_now: bool) -> void:
	_visibility().set_hud_visible(visible_now)
func toggle_hud() -> bool:
	return _visibility().toggle_hud()
func is_hud_visible() -> bool: return _hud_visible
## AI-only spectator view (no human seat): hide the dynamic HUD/minimap and
## stop its event/insight/territory work; static labels + result overlay remain.
func is_ai_only_view() -> bool:
	return _ai_only_view
func set_ai_only_view(enabled: bool) -> void:
	if _ai_only_view == enabled:
		return
	_ai_only_view = enabled
	_resource_event_bridge.dispose()
	if not is_node_ready():
		return
	_territory_panel.set_auto_process(not enabled)
	if enabled:
		_apply_hud_visibility_view()
		return
	_resource_event_bridge.bind(_world, Callable(_resource_insights, "request_refresh"))
	if _world != null and is_instance_valid(_world):
		refresh_resource_insights()
	_apply_hud_visibility_view()
## Hero camera mode hides only the bottom RTS band (minimap, command menu,
## resource stack, idle-worker button and queue strips); top-bar indicators stay
## readable. Manual HUD visibility (_hud_visible) is never overwritten and the
## exact prior bottom-band visibility is restored on exit.
func set_hero_mode_hud_active(active: bool) -> void:
	_visibility().set_hero_mode_hud_active(active)
func is_hero_mode_hud_active() -> bool: return _hero_mode_hud_active
func is_hero_mode_bottom_hud_hidden() -> bool:
	return _visibility().is_hero_mode_bottom_hud_hidden()
func get_hero_mode_bottom_hud_restore_state() -> Dictionary:
	return _visibility().get_hero_mode_bottom_hud_restore_state()
func get_hud_root() -> Control: return _root
func get_hud_hidden_hint() -> Control: return _hud_hidden_hint
func get_hud_hidden_hint_text() -> String: return HUD_HIDDEN_HINT_TEXT
func set_input_blocked(blocked: bool) -> void:
	_visibility().set_input_blocked(blocked)
func set_controls_visible(visible_now: bool) -> void:
	_visibility().set_controls_visible(visible_now)
func is_controls_card_visible() -> bool: return _controls_visible
func _apply_hud_visibility_view() -> void: _visibility().apply_hud_visibility_view()
func _apply_result_view() -> void: _result_overlay_api()._apply_result_view()
func _refresh_result_prompt_visibility() -> void: _result_overlay_api()._refresh_result_prompt_visibility()
func _apply_result_cue(glyph: String, color: Color) -> void: _result_overlay_api()._apply_result_cue(glyph, color)
func get_feedback_cue_glyph() -> String:
	return _visibility().get_feedback_cue_glyph()
func get_effective_toast_duration_seconds() -> float:
	return _visibility().get_effective_toast_duration_seconds()
func get_team_cue(team_id: int = 1) -> Dictionary:
	return _visibility().get_team_cue(team_id)

# --- Selection summary / context ---------------------------------------------
func set_selection_summary(title: String, health_text: String, status_text: String) -> void:
	_selection_view().set_selection_summary(title, health_text, status_text)
func clear_selection_summary() -> void:
	_selection_view().clear_selection_summary()
func set_selection_context(context: Dictionary) -> void:
	_selection_view().set_selection_context(context)
func get_selection_title() -> String: return _selection_title
func get_selection_health_text() -> String: return _selection_health
func get_selection_status_text() -> String: return _selection_status
func get_selection_text() -> String:
	return _queries().selection_text()
func set_selection_chips(chips: Array, overflow: int = 0) -> void:
	_selection_view().set_selection_chips(chips, overflow)
func get_selection_chips() -> Array[Control]:
	return _queries().selection_chips()
func get_selection_chip_count() -> int:
	return _selection_chips.size()
func get_selection_overflow_count() -> int: return _selection_overflow
func get_selection_chip_icon(unit_id: StringName) -> Texture2D:
	return SkirmishHudIcons.get_icon(unit_id)

# --- Build menu API ----------------------------------------------------------
func set_build_menu_available(available: bool) -> void:
	_commands().set_build_menu_available(available)
func is_build_menu_available() -> bool: return _build_menu_available
func is_build_bar_visible() -> bool:
	return is_node_ready() and _command_menu.is_visible_in_tree() and _command_menu.get_context() == &"worker"
func get_command_menu() -> SkirmishCommandMenu: return _command_menu
func get_minimap() -> SkirmishMinimap: return _minimap
func is_command_menu_visible() -> bool:
	return is_node_ready() and _command_menu.is_visible_in_tree()
func is_selection_panel_visible() -> bool:
	return is_command_menu_visible()
func get_command_menu_context() -> StringName:
	return _command_menu.get_context() if is_node_ready() else &""
func get_active_tab() -> StringName:
	if is_node_ready() and _command_menu != null:
		var menu_tab: StringName = _command_menu.get_active_tab()
		if menu_tab != &"":
			return menu_tab
	return _active_tab
func select_command_tab(tab_id: StringName) -> void:
	_commands().select_command_tab(tab_id)
func get_build_button_ids() -> Array[StringName]:
	return _commands().get_build_button_ids()
func get_build_button(building_id: StringName) -> Button:
	return _commands().build_button(building_id)
func press_build_button(building_id: StringName) -> bool:
	return _commands().press_build_button(building_id)
func set_build_mode_active(building_id: StringName) -> void:
	_commands().set_build_mode_active(building_id)
func is_build_mode_active() -> bool: return _build_mode_id != &""
func get_build_mode_id() -> StringName: return _build_mode_id
func set_build_hint(text: String) -> void:
	_commands().set_build_hint(text)
func get_build_hint_text() -> String: return _build_hint_text
func set_context_hint(text: String) -> void:
	_commands().set_context_hint(text)
func get_context_hint_text() -> String: return _context_hint_text
func _detail_hint(fallback: String) -> String: return _commands().detail_hint(fallback)
func get_build_button_text(building_id: StringName) -> String:
	return _commands().build_button_text(building_id)
func get_train_button_text(unit_id: StringName) -> String:
	return _commands().train_button_text(unit_id)
func get_tile_button(tile_id: String) -> Button:
	return _commands().tile_button(tile_id)
func get_tile_tooltip(tile_id: String) -> String:
	return _commands().tile_tooltip(tile_id)
func get_tile_data(tile_id: String) -> Dictionary:
	return _commands().tile_data(tile_id)
func get_hero_skill_active_tab_id() -> StringName:
	return _commands().hero_skill_active_tab_id()
func get_hero_skill_tile_ids() -> Array[String]:
	return _commands().hero_skill_tile_ids()
func get_hero_skill_tile_ability_id(tile_id: String) -> StringName:
	return _commands().hero_skill_tile_ability_id(tile_id)
func get_hero_recall_tile_id() -> String:
	return _commands().hero_recall_tile_id()
func get_building_cost(building_id: StringName) -> Dictionary:
	return _commands().building_cost(building_id)

# --- Train options -----------------------------------------------------------
func show_train_options(building: Variant) -> void:
	_state_updates().show_train_options(building)
func get_train_button_ids() -> Array[StringName]:
	return _train_ids.duplicate()
func get_train_button(unit_id: StringName) -> Button:
	return _commands().train_button(unit_id)
func press_train_button(unit_id: StringName) -> bool:
	return _commands().press_train_button(unit_id)
func is_train_panel_visible() -> bool:
	return is_node_ready() and _command_menu.is_visible_in_tree() and _command_menu.get_active_tab() == &"train"
func update_training_queue(queue: Array, progress: float) -> void:
	_state_updates().update_training_queue(queue, progress)
func get_queue_text() -> String: return _train_queue_text
func get_progress_value() -> float: return _train_progress

# --- Worker actions: specialization + drill ----------------------------------
func show_worker_actions(spec_options: Array, drill_options: Array) -> void:
	_state_updates().show_worker_actions(spec_options, drill_options)
func get_specialize_button_ids() -> Array[StringName]:
	return _commands().specialize_button_ids()
func get_specialize_button(spec_id: StringName) -> Button:
	return _commands().specialize_button(spec_id)
func press_specialize_button(spec_id: StringName) -> bool:
	return _commands().press_specialize_button(spec_id)
func get_specialize_buttons() -> Array[Button]:
	return _commands().specialize_buttons()
func get_specialize_button_text(spec_id: StringName) -> String:
	return _commands().specialize_button_text(spec_id)
func get_drill_buttons() -> Array[Button]:
	return _commands().drill_buttons()
func get_drill_button_text(building_entity_id: int, unit_id: StringName) -> String:
	return _commands().drill_button_text(building_entity_id, unit_id)
func get_drill_options() -> Array[Dictionary]:
	return _drill_options.duplicate(true)
func get_drill_button(building_entity_id: int, unit_id: StringName) -> Button:
	return _commands().drill_button(building_entity_id, unit_id)
func press_drill_button(building_entity_id: int, unit_id: StringName) -> bool:
	return _commands().press_drill_button(building_entity_id, unit_id)

# --- Progression snapshots ---------------------------------------------------
func update_age_status(status: Dictionary) -> void:
	_state_updates().update_age_status(status)
func get_current_age_name() -> String: return _current_age_name
func get_current_age_id() -> StringName: return _current_age_id
func get_next_age_name() -> String: return _next_age_name
func is_age_advancing() -> bool: return _age_advancing
func get_age_progress_value() -> float: return _age_progress
func get_age_icon_key() -> StringName:
	return _state_updates().age_icon_key()
func press_age_button() -> bool:
	return _commands().press_age_button()
func current_age_button_text() -> String:
	return _state_updates().current_age_button_text()
func get_age_tile_id() -> String:
	return _age_tile_id()
func _age_tile_id() -> String: return _state_updates().age_tile_id()
func update_research_snapshot(snapshot: Dictionary) -> void:
	_state_updates().update_research_snapshot(snapshot)
func get_research_row_ids_for_building(building_id: StringName) -> Array[StringName]:
	return _host_building_tech_ids(building_id)
func press_research_tile(tech_id: StringName) -> bool:
	return _commands().press_research_tile(tech_id)
func get_active_research_text() -> String:
	return _state_updates().active_research_text()
func is_progression_active() -> bool:
	return _age_advancing or _research_active_id != &""

# --- Building upgrade --------------------------------------------------------
func show_upgrade_option(
	building_entity_id: int,
	target_name: String,
	cost: Dictionary,
	upgrading: bool = false,
	progress: float = 0.0,
	reason_text: String = "",
	target_id: StringName = &"",
	time_seconds: float = -1.0
) -> void:
	_upgrade_state().show_upgrade_option(building_entity_id, target_name, cost, upgrading, progress, reason_text, target_id, time_seconds)
func show_upgrade_options(
	building_entity_id: int,
	options: Array,
	upgrading: bool = false,
	progress: float = 0.0,
	active_target_id: StringName = &""
) -> void:
	_upgrade_state().show_upgrade_options(building_entity_id, options, upgrading, progress, active_target_id)
func hide_upgrade_option() -> void:
	_upgrade_state().hide_upgrade_option()
func get_upgrade_button() -> Button:
	return _commands().upgrade_button()
func get_upgrade_button_text() -> String: return _upgrade_text
func get_upgrade_entity_id() -> int: return _upgrade_entity_id if _upgrade_visible else 0
func is_upgrade_option_visible() -> bool: return _upgrade_visible
func press_upgrade_button() -> bool:
	return _commands().press_upgrade_button()
func get_upgrade_tile_ids() -> Array[String]:
	return _commands().upgrade_tile_ids()
func get_upgrade_tile_target_id(tile_id: String = "upgrade") -> StringName:
	return _commands().upgrade_tile_target_id(tile_id)
func get_upgrade_option_count() -> int:
	return _upgrade_tile_options.size()
func get_upgrade_tile_text(tile_id: String = "upgrade") -> String:
	return _commands().upgrade_tile_text(tile_id)
func _normalize_upgrade_option(raw: Dictionary) -> Dictionary: return _upgrade_state()._normalize_upgrade_option(raw)
func _apply_upgrade_state(building_entity_id: int, entries: Array[Dictionary], upgrading: bool, progress: float, active_target_id: StringName) -> void: _upgrade_state()._apply_upgrade_state(building_entity_id, entries, upgrading, progress, active_target_id)
func _upgrade_time_from_world(building_entity_id: int) -> float: return _upgrade_state()._upgrade_time_from_world(building_entity_id)

# --- Combat log --------------------------------------------------------------
func update_combat_log(entries: Array) -> void:
	_state_updates().update_combat_log(entries)
func is_combat_log_open() -> bool: return _combat_log_open
func set_combat_log_open(open: bool) -> void:
	_state_updates().set_combat_log_open(open)
func toggle_combat_log() -> bool:
	return _state_updates().toggle_combat_log()
func close_secondary_panel() -> bool:
	return _state_updates().close_secondary_panel()
func close_research_panel() -> bool:
	return close_secondary_panel()
func get_combat_log_entry_texts() -> Array[String]:
	return _combat_log_entry_texts.duplicate()

# --- Focus button / feedback / result ----------------------------------------
func get_focus_button() -> Button:
	return _commands().focus_button()
func get_focus_button_text() -> String: return FOCUS_BUTTON_TEXT
func press_focus_button() -> bool:
	return _commands().press_focus_button()
func _on_focus_button_pressed() -> void: focus_button_pressed.emit()
func show_feedback(message: String, is_error: bool = false) -> void:
	_result_overlay_api().show_feedback(message, is_error)
func show_world_event_banner(message: String, duration: float = HudWorldEventBanner.DURATION_SECONDS) -> void:
	if _world_event_banner != null:
		_world_event_banner.show_message(message, duration)
func get_world_event_banner_text() -> String:
	return _world_event_banner.get_text() if _world_event_banner != null else ""
func is_world_event_banner_visible() -> bool:
	return _world_event_banner != null and _world_event_banner.is_visible()
func get_world_event_banner_remaining() -> float:
	return _world_event_banner.get_remaining() if _world_event_banner != null else 0.0
func advance_world_event_banner(delta: float) -> void:
	if _world_event_banner != null:
		_world_event_banner.advance(delta)
func _apply_feedback_view() -> void: _result_overlay_api()._apply_feedback_view()
func get_feedback_text() -> String: return _feedback_text
func is_feedback_error() -> bool: return _feedback_is_error
func is_feedback_visible() -> bool: return _feedback_toast != null and _feedback_toast.visible
func _schedule_feedback_clear(sequence: int) -> void: _result_overlay_api()._schedule_feedback_clear(sequence)
func _on_feedback_timeout(sequence: int) -> void: _result_overlay_api()._on_feedback_timeout(sequence)

# --- Command layer: queue strip + under-attack alert -------------------------
func _setup_command_layer_widgets() -> void: _command_layer()._setup_command_layer_widgets()
func set_order_queue_entries(entries: Array, unit_label: String = "") -> void:
	_command_layer().set_order_queue_entries(entries, unit_label)
func get_order_queue_strip() -> OrderQueueStrip: return _order_queue_strip
func get_production_queue_strip() -> ProductionQueueStrip: return _production_queue_strip
func _on_production_queue_chip_cancel(index: int) -> void: _command_layer()._on_production_queue_chip_cancel(index)
func _on_production_queue_clear_requested() -> void: _command_layer()._on_production_queue_clear_requested()
func press_production_queue_clear() -> bool:
	if _production_queue_strip == null:
		return false
	return _production_queue_strip.press_clear()
func set_current_formation(formation: StringName) -> void:
	_command_layer().set_current_formation(formation)
func get_current_formation() -> StringName: return _current_formation
func get_stance_cycle_key() -> String:
	return HelpContentBuilder.get_action_keys_text(&"cycle_stance", "")
func _stance_context() -> Dictionary: return _command_layer()._stance_context()
func show_under_attack_alert(position: Vector3, severity: StringName = &"unit", entity_name: String = "") -> void:
	_command_layer().show_under_attack_alert(position, severity, entity_name)
func advance_under_attack_alert(delta: float) -> void:
	_command_layer().advance_under_attack_alert(delta)
func _apply_under_attack_view() -> void: _command_layer()._apply_under_attack_view()
func is_under_attack_alert_visible() -> bool: return _under_attack_toast != null and _under_attack_toast.visible
func get_under_attack_alert_text() -> String: return _under_attack_text
func get_under_attack_alert_remaining() -> float: return _under_attack_remaining
func get_under_attack_alert_position() -> Vector3: return _under_attack_position
func get_under_attack_alert_severity() -> StringName: return _under_attack_severity
func get_under_attack_toast() -> PanelContainer: return _under_attack_toast

# --- Result overlay ----------------------------------------------------------
func show_result(title: String, message: String) -> void:
	_result_overlay_api().show_result(title, message)
func show_match_result(snapshot: Dictionary) -> void:
	_result_overlay_api().show_match_result(snapshot)
func hide_result() -> void:
	_result_overlay_api().hide_result()
func is_result_visible() -> bool: return _result_visible
func is_result_rich() -> bool: return _result_visible and _result_rich
func get_result_details_panel() -> MatchResultPanel:
	return _result_details if is_node_ready() else null
func get_result_view() -> Dictionary:
	return _result_view.duplicate(true)
func get_result_reason_text() -> String:
	return _result_overlay_api().get_result_reason_text()
func get_result_stats() -> Array[Dictionary]:
	return _result_overlay_api().get_result_stats()
func are_result_buttons_visible() -> bool:
	return _result_overlay_api().are_result_buttons_visible()
func get_result_rematch_button() -> Button:
	return _result_details.get_rematch_button() if is_node_ready() else null
func get_result_return_button() -> Button:
	return _result_details.get_return_button() if is_node_ready() else null
func press_result_rematch() -> bool:
	return _result_overlay_api().press_result_rematch()
func press_result_return_to_menu() -> bool:
	return _result_overlay_api().press_result_return_to_menu()
func _on_result_rematch_pressed() -> void: _result_overlay_api()._on_result_rematch_pressed()
func _on_result_menu_pressed() -> void: _result_overlay_api()._on_result_menu_pressed()
func get_result_title() -> String: return _result_title
func get_result_message() -> String: return _result_message
func get_result_prompt_text() -> String: return _result_prompt_text
func get_result_overlay() -> Control: return _result_overlay

# --- Territory HUD widget ----------------------------------------------------
func get_territory_panel() -> TerritoryHudPanel:
	return _territory_panel if is_node_ready() else null
func is_territory_hud_visible() -> bool:
	return is_node_ready() and _territory_panel != null and _territory_panel.is_active()
func is_territory_panel_expanded() -> bool:
	return is_node_ready() and _territory_panel != null and _territory_panel.is_expanded()
func set_territory_panel_expanded(expanded: bool) -> void:
	_command_layer().set_territory_panel_expanded(expanded)
func get_territory_toggle_button() -> Button:
	return _territory_panel.get_toggle_button() if is_node_ready() and _territory_panel != null else null
func _on_territory_expanded_changed(_expanded: bool) -> void: _command_layer()._on_territory_expanded_changed(_expanded)
func _apply_territory_panel_layout() -> void: _command_layer()._apply_territory_panel_layout()
func get_territory_view() -> Dictionary:
	return _territory_panel.get_view() if is_node_ready() else {}
func refresh_territory_hud() -> void:
	_command_layer().refresh_territory_hud()
func set_territory_auto_process(enabled: bool) -> void:
	if is_node_ready() and _territory_panel != null:
		_territory_panel.set_auto_process(enabled)

# --- Integrated CommandMenu view builder -------------------------------------
func begin_menu_batch() -> void: _menu_batch_depth += 1
func end_menu_batch() -> void:
	if _menu_batch_depth > 0:
		_menu_batch_depth -= 1
	if _menu_batch_depth == 0 and _menu_batch_dirty:
		_menu_batch_dirty = false
		_refresh_command_menu()
func is_menu_batch_active() -> bool: return _menu_batch_depth > 0
func _on_menu_dirty() -> void:
	if _menu_batch_depth > 0:
		_menu_batch_dirty = true
		return
	_refresh_command_menu()
func _refresh_command_menu() -> void: _menu_state().refresh_command_menu()
func _menu_state_signature() -> String: return _menu_state().menu_state_signature()
func _train_building_signature() -> String: return _menu_state().train_building_signature()
func _hero_skills_probe_signature(entries: Array[Dictionary], mounted: bool) -> String: return _menu_state().hero_skills_probe_signature(entries, mounted)
func _menu_world_probe(context: StringName) -> String: return _menu_state().menu_world_probe(context)
func _world_owned_buildings_digest(args: Array) -> String: return _menu_state().world_owned_buildings_digest(args)
func _menu_input_signature(context: StringName) -> String: return _menu_state().menu_input_signature(context)
func _resolve_context() -> StringName: return _menu_state().resolve_context()
func _context_key_for(context: StringName) -> String: return _menu_state().context_key_for(context)
func _selected_building_info() -> Dictionary: return _menu_state().selected_building_info()
func _build_header() -> Dictionary: return _selection_view()._build_header()
func _compact_garrison_header_status(status: String) -> String: return _menu_state().compact_garrison_header_status(status)
func _parse_health_numbers(text: String) -> Array[float]: return _menu_state().parse_health_numbers(text)
func _build_mode_header(icon_key: StringName, kicker: String, title: String, status: String) -> Dictionary: return _menu_state().build_mode_header(icon_key, kicker, title, status)
func _make_tab(tab_id: StringName, icon_key: StringName, tooltip: String) -> Dictionary: return _menu_state().make_tab(tab_id, icon_key, tooltip)
func _controls_tab_button() -> Button: return _menu_state().controls_tab_button()
func _host_building_tech_ids(building_id: StringName) -> Array[StringName]: return _menu_state().host_building_tech_ids(building_id)
func _age_host_building_id() -> StringName: return _menu_state().age_host_building_id()
func _building_tabs(info: Dictionary) -> Array[Dictionary]: return _menu_state().building_tabs(info)
func _worker_tabs() -> Array[Dictionary]: return _menu_state().worker_tabs()
func _build_menu_view(context: StringName = &"") -> Dictionary: return _menu_views()._build_menu_view(context)
func _build_sectioned_view(context: StringName, view: Dictionary) -> Dictionary: return _menu_views()._build_sectioned_view(context, view)
func _tab_ids(tabs: Array[Dictionary]) -> Array[StringName]: return _menu_views()._tab_ids(tabs)
func _fill_worker_view(view: Dictionary) -> Dictionary: return _menu_views()._fill_worker_view(view)
func _make_plant_sapling_tile() -> Dictionary: return _menu_views()._make_plant_sapling_tile()
func press_plant_sapling_button() -> bool:
	return _commands().press_plant_sapling_button()
func _make_demolish_tile() -> Dictionary: return _menu_views()._make_demolish_tile()
func press_demolish_button() -> bool:
	return _commands().press_demolish_button()
func _fill_build_tab(view: Dictionary) -> Dictionary: return _menu_views()._fill_build_tab(view)
func _fill_worker_tab(view: Dictionary) -> Dictionary: return _menu_views()._fill_worker_tab(view)
func _string_ids(ids: Array) -> Array[String]: return _menu_views()._string_ids(ids)
func _fill_building_view(view: Dictionary) -> Dictionary: return _menu_building_view()._fill_building_view(view)
func _garrison_state_for_host(entity_id: int, building_id: StringName = &"") -> Dictionary: return _menu_building_view()._garrison_state_for_host(entity_id, building_id)
func _fill_garrison_tab(view: Dictionary, info: Dictionary) -> Dictionary: return _menu_building_view()._fill_garrison_tab(view, info)
func press_garrison_alarm_tile() -> bool:
	return _commands().press_garrison_alarm_tile()
func get_garrison_tile_label() -> String:
	return _commands().garrison_tile_label()
func get_garrison_status_text() -> String:
	return _commands().garrison_status_text()
func _hero_recall_supported() -> bool: return _menu_building_view()._hero_recall_supported()
func _hero_recall_snapshot() -> Dictionary: return _menu_building_view()._hero_recall_snapshot()
func _hero_recall_cost(raw: Variant) -> Dictionary: return _menu_building_view()._hero_recall_cost(raw)
func _hero_recall_missing_text(missing: Variant, cost: Dictionary) -> String: return _menu_building_view()._hero_recall_missing_text(missing, cost)
func _fill_hero_recall_tab(view: Dictionary, info: Dictionary) -> Dictionary: return _menu_building_view()._fill_hero_recall_tab(view, info)
func _fill_building_card(view: Dictionary, info: Dictionary) -> Dictionary: return _menu_building_view()._fill_building_card(view, info)
func _fill_building_progress_view(view: Dictionary) -> Dictionary: return _menu_building_view()._fill_building_progress_view(view)
func _fill_train_tab(view: Dictionary, info: Dictionary) -> Dictionary: return _menu_building_view()._fill_train_tab(view, info)
func _find_research_entry(tech_id: StringName) -> Dictionary: return _menu_building_view()._find_research_entry(tech_id)
func _synthesize_research_entry(tech_id: StringName) -> Dictionary: return _menu_building_view()._synthesize_research_entry(tech_id)
func _fill_research_tab(view: Dictionary, info: Dictionary) -> Dictionary: return _menu_building_view()._fill_research_tab(view, info)
func _fill_age_tab(view: Dictionary, info: Dictionary) -> Dictionary: return _menu_building_view()._fill_age_tab(view, info)
func _fill_upgrade_tab(view: Dictionary, info: Dictionary) -> Dictionary: return _menu_building_view()._fill_upgrade_tab(view, info)
func _build_upgrade_tile(option: Dictionary, tile_id: String, entity_id: int) -> Dictionary: return _menu_building_view()._build_upgrade_tile(option, tile_id, entity_id)

func _resolve_upgrade_entries(info: Dictionary) -> Array[Dictionary]: return _upgrade_state()._resolve_upgrade_entries(info)
func _world_has_upgrade_options() -> bool: return _world != null and is_instance_valid(_world) and _world.has_method(&"get_upgrade_options")
func _fetch_world_upgrade_options(entity_id: int) -> Array[Dictionary]: return _upgrade_state()._fetch_world_upgrade_options(entity_id)
func _upgrade_option_tile_id(option: Dictionary, index: int, used_ids: Array[String]) -> String: return _upgrade_state()._upgrade_option_tile_id(option, index, used_ids)
func _is_active_upgrade_option(option: Dictionary) -> bool: return _upgrade_state()._is_active_upgrade_option(option)
func _lifecycle_block_text(reason: StringName) -> String: return _upgrade_state()._lifecycle_block_text(reason)
func _upgrade_reason_text(reason_code: StringName, fallback_text: String = "") -> String: return _upgrade_state()._upgrade_reason_text(reason_code, fallback_text)
func _upgrade_icon_key(target_id: StringName, target_name: String) -> StringName: return _upgrade_state()._upgrade_icon_key(target_id, target_name)
func _fill_multi_view(view: Dictionary) -> Dictionary: return _menu_views()._fill_multi_view(view)
func _fill_multi_orders_tab(view: Dictionary) -> Dictionary: return _menu_views()._fill_multi_orders_tab(view)
func _card_body_lines(raw_status: String, fallback: String) -> Array[String]: return _menu_views()._card_body_lines(raw_status, fallback)
func _hero_skills_supported() -> bool: return _hero_view()._hero_skills_supported()
func _selection_hero_entity_id() -> int: return _hero_view()._selection_hero_entity_id()
func _is_own_hero_selected() -> bool: return _selection_hero_entity_id() > 0
func _hero_skill_entries() -> Array[Dictionary]: return _hero_view()._hero_skill_entries()
func _hero_mounted() -> bool: return _hero_view()._hero_mounted()
func _hero_skill_signature(entries: Array[Dictionary], mounted: bool) -> String: return _hero_view()._hero_skill_signature(entries, mounted)
func _hero_tabs() -> Array[Dictionary]: return _hero_view()._hero_tabs()
func _fill_hero_view(view: Dictionary) -> Dictionary: return _hero_view()._fill_hero_view(view)
func _build_hero_skill_tile(entry: Dictionary, mounted: bool) -> Dictionary: return _hero_view()._build_hero_skill_tile(entry, mounted)
func _fill_hero_skills_tab(view: Dictionary, skills: Array[Dictionary]) -> Dictionary: return _hero_view()._fill_hero_skills_tab(view, skills)
func _refresh_hero_skill_tiles_if_changed() -> void: _hero_view()._refresh_hero_skill_tiles_if_changed()
func _ship_cargo_manifest_text(ship_entity_id: int) -> String: return _menu_handlers()._ship_cargo_manifest_text(ship_entity_id)
func _garrison_occupant_rows(entity_id: int) -> Array[Dictionary]: return _menu_handlers()._garrison_occupant_rows(entity_id)
func get_ship_cargo_manifest_text(ship_entity_id: int) -> String:
	return _ship_cargo_manifest_text(ship_entity_id)
func get_ship_unload_button(ship_entity_id: int) -> Button:
	return _commands().ship_unload_button(ship_entity_id)
func press_ship_unload_button(ship_entity_id: int) -> bool:
	return _commands().press_ship_unload_button(ship_entity_id)
func get_garrison_release_tile_id(building_entity_id: int) -> String: return "release_garrison:%d" % building_entity_id
func get_garrison_release_button(building_entity_id: int) -> Button:
	return _commands().garrison_release_button(building_entity_id)
func press_garrison_release_tile(building_entity_id: int) -> bool:
	return _commands().press_garrison_release_tile(building_entity_id)
func get_garrison_occupant_summary(building_entity_id: int) -> String:
	return _menu_handlers().get_garrison_occupant_summary(building_entity_id)
func _fill_card_view(view: Dictionary) -> Dictionary: return _menu_views()._fill_card_view(view)
func _fill_stance_tab(view: Dictionary) -> Dictionary: return _menu_views()._fill_stance_tab(view)
func _fill_log_view(view: Dictionary) -> Dictionary: return _menu_views()._fill_log_view(view)
func _fill_controls_view(view: Dictionary) -> Dictionary: return _menu_views()._fill_controls_view(view)
func _on_menu_tile_pressed(action: StringName, tile_id: String) -> void: _menu_handlers()._on_menu_tile_pressed(action, tile_id)
func _on_menu_tab_selected(tab_id: StringName) -> void: _menu_handlers()._on_menu_tab_selected(tab_id)
func _resolve_buildable_ids() -> Array[StringName]: return _definition_glue()._resolve_buildable_ids()
func _make_build_tile(building_id: StringName) -> Dictionary: return _definition_glue()._make_build_tile(building_id)
func _build_block_text(building_id: StringName, cost: Dictionary) -> String: return _definition_glue()._build_block_text(building_id, cost)
func _fallback_missing_prerequisites(building_id: StringName) -> Array[StringName]: return _definition_glue()._fallback_missing_prerequisites(building_id)
func _missing_prerequisite_text(raw: Variant) -> String: return _definition_glue()._missing_prerequisite_text(raw)
func _building_role_summary(building_id: StringName) -> String: return _definition_glue()._building_role_summary(building_id)
func _building_display_name(building_id: StringName) -> String: return _definition_glue()._building_display_name(building_id)
func _unit_display_name(unit_id: StringName) -> String: return _definition_glue()._unit_display_name(unit_id)
func _building_id_for_display_name(display_name: String) -> StringName: return _definition_glue()._building_id_for_display_name(display_name)
func _lookup_definition(method_name: StringName, content_id: StringName) -> Variant: return _definition_glue()._lookup_definition(method_name, content_id)
func _def_get(definition: Variant, key: String, fallback: Variant = null) -> Variant: return HUD_DEFINITION_RULES_SCRIPT.def_get(definition, key, fallback)
func _definition_cost(definition: Variant) -> Dictionary: return HUD_DEFINITION_RULES_SCRIPT.definition_cost(definition)
func _effective_unit_cost(unit_id: StringName, definition: Variant) -> Dictionary: return _definition_glue()._effective_unit_cost(unit_id, definition)
func _normalize_cost_entries(raw: Dictionary) -> Dictionary: return HUD_DEFINITION_RULES_SCRIPT.normalize_cost_entries(raw)
func _definition_text(definition: Variant, key: String) -> String: return HUD_DEFINITION_RULES_SCRIPT.definition_text(definition, key)

# --- Affordability / unlock / world facade helpers ---------------------------
func _owned_resource(kind: StringName) -> int: return HUD_DEFINITION_RULES_SCRIPT.owned_resource(kind, _wood_value, _stone_value, _gold_value, _food_value)
func _can_afford(cost: Dictionary) -> bool: return HUD_DEFINITION_RULES_SCRIPT.can_afford(cost, _wood_value, _stone_value, _gold_value, _food_value)
func _not_enough_text(cost: Dictionary) -> String: return HUD_DEFINITION_RULES_SCRIPT.not_enough_text(cost, _wood_value, _stone_value, _gold_value, _food_value)
func _unlock_block_text(item_id: StringName) -> String: return _definition_glue()._unlock_block_text(item_id)
func _population_capped_for(pop_cost: int) -> bool: return HUD_DEFINITION_RULES_SCRIPT.population_capped(_population_used, _population_cap, pop_cost)
func _bool_world_call(method_name: StringName, args: Array, fallback: bool) -> bool: return _definition_glue()._bool_world_call(method_name, args, fallback)
func _has_world_method(method_name: StringName) -> bool: return _world != null and is_instance_valid(_world) and _world.has_method(method_name)
func _world_call(method_name: StringName, args: Array = []) -> Variant: return _definition_glue()._world_call(method_name, args)
func _is_object_alive(candidate: Variant) -> bool: return _definition_glue()._is_object_alive(candidate)

# --- Minimap-side resource column & idle workers -----------------------------
func set_input_controller(controller: Object) -> void:
	_resource_view().set_input_controller(controller)
func set_local_player_id(player_id: int) -> void:
	_resource_view().set_local_player_id(player_id)
func get_local_player_id() -> int: return _local_player_id
func reset_resource_rates() -> void:
	_resource_view().reset_resource_rates()
func refresh_resource_insights() -> void:
	_resource_view().refresh_resource_insights()
func get_resource_event_connection_count() -> int:
	return _resource_event_bridge.connection_count()
func _resource_row_control(kind: StringName) -> Control: return _resource_insights.row_control(kind)
func _can_show_resource_tooltips() -> bool: return _resource_view()._can_show_resource_tooltips()
func _clear_resource_hover() -> void: _resource_insights.clear_hover()
func _on_resource_row_mouse_entered(kind: StringName) -> void: _resource_view()._on_resource_row_mouse_entered(kind)
func _on_resource_row_mouse_exited(kind: StringName) -> void: _resource_view()._on_resource_row_mouse_exited(kind)
func _on_idle_workers_button_mouse_entered() -> void: _resource_view()._on_idle_workers_button_mouse_entered()
func _on_idle_workers_button_mouse_exited() -> void: _resource_view()._on_idle_workers_button_mouse_exited()
func _on_idle_workers_button_gui_input(event: InputEvent) -> void: _resource_view()._on_idle_workers_button_gui_input(event)
func _on_idle_workers_button_pressed() -> void: _resource_view()._on_idle_workers_button_pressed()
func press_idle_workers_button(additive: bool = false) -> bool:
	return _resource_view().press_idle_workers_button(additive)
func get_resource_column() -> Control: return _resource_column
func get_resource_row(kind: StringName) -> Control:
	return _resource_row_control(kind)
func get_idle_workers_button() -> Button: return _idle_workers_button
func get_idle_workers_text() -> String: return _idle_workers_button.text if _idle_workers_button != null else ""
func get_idle_worker_count() -> int:
	return _resource_insights.get_idle_worker_count()
func get_idle_workers_tooltip_text() -> String: return ResourceHudRates.IDLE_TOOLTIP_TEXT
func get_resource_tooltip() -> Control: return _resource_tooltip
func get_resource_tooltip_label() -> Label: return _resource_tooltip_label
func is_resource_tooltip_visible() -> bool: return _resource_tooltip != null and _resource_tooltip.visible
func get_resource_tooltip_text(kind: StringName) -> String:
	return _resource_insights.get_tooltip_text(kind)
func get_resource_rate_per_minute(kind: StringName, now_seconds: float = -1.0) -> float:
	return _resource_insights.get_rate_per_minute(kind, now_seconds)
func get_column_value_text(kind: StringName) -> String:
	return _queries().column_value_text(kind)

# --- Top-right bar: menu button + compact chat box ---------------------------
func _setup_top_bar() -> void: _chat_panel_api()._setup_top_bar()
func _setup_chat_panel() -> void: _chat_panel_api()._setup_chat_panel()
func _on_menu_button_pressed() -> void:
	_close_chat_log(true)
	menu_requested.emit()
	var host: Node = get_parent()
	if host != null and host.has_method("open_pause_menu"):
		host.call("open_pause_menu")
func press_menu_button() -> bool:
	return _queries().press_menu_button()
func _on_chat_send_button_pressed() -> void: _chat_panel_api()._on_chat_send_button_pressed()
func _on_chat_log_button_pressed() -> void: _chat_panel_api()._on_chat_log_button_pressed()
func _on_chat_input_focus_entered() -> void: _chat_panel_api()._on_chat_input_focus_entered()
func _on_chat_box_gui_input(event: InputEvent) -> void: _chat_panel_api()._on_chat_box_gui_input(event)
func focus_chat_input() -> bool:
	return _chat_panel_api().focus_chat_input()
func is_text_input_focused() -> bool:
	return TextFocusGuard.has_text_focus(self)
func _on_chat_input_gui_input(event: InputEvent) -> void: _chat_panel_api()._on_chat_input_gui_input(event)
func _on_chat_input_submitted(_text: String) -> void: _chat_panel_api()._on_chat_input_submitted(_text)
func _submit_compact_chat() -> bool: return _chat_panel_api()._submit_compact_chat()
func _on_chat_message_submitted(channel: StringName, text: String) -> void: _chat_panel_api()._on_chat_message_submitted(channel, text)
func _on_chat_panel_closed() -> void: _chat_panel_api()._on_chat_panel_closed()
func _open_chat_log() -> void: _chat_panel_api()._open_chat_log()
func _close_chat_log(release_focus: bool = false) -> void: _chat_panel_api()._close_chat_log(release_focus)
func _is_chat_log_open() -> bool: return _chat_panel_api()._is_chat_log_open()
func _is_chat_input_editable() -> bool: return _chat_panel_api()._is_chat_input_editable()
func _refresh_chat_input_state() -> void: _chat_panel_api()._refresh_chat_input_state()
func _refresh_chat_unread_badge() -> void: _chat_panel_api()._refresh_chat_unread_badge()
func configure_chat(chat_client: Object, local_slot: int = 1, local_team_id: int = 0, local_player_name: String = LOCAL_PLAYER_NAME) -> void:
	_chat_panel_api().configure_chat(chat_client, local_slot, local_team_id, local_player_name)
	_onboarding_hints.set_multiplayer(_is_multiplayer_hints_context())
func _sync_chat_from_client() -> void: _chat_panel_api()._sync_chat_from_client()
func _on_chat_client_changed() -> void: _chat_panel_api()._on_chat_client_changed()
func _on_chat_client_notice(message: String) -> void: _chat_panel_api()._on_chat_client_notice(message)

# --- Top-right / chat query API ----------------------------------------------
func get_match_strip() -> Control: return _match_strip
func get_objective_label() -> Label: return _objective_label
func get_objective_text() -> String: return OBJECTIVE_TEXT
func get_top_right_bar() -> Control: return _top_right_bar
func get_menu_button() -> Button: return _menu_button
func get_menu_button_text() -> String: return MENU_BUTTON_TEXT
func get_menu_button_tooltip() -> String: return MENU_BUTTON_TOOLTIP
func get_chat_box() -> Control: return _chat_box
func get_chat_input() -> LineEdit: return _chat_input
func get_chat_send_button() -> Button: return _chat_send_button
func get_chat_log_button() -> Button: return _chat_log_button
func get_chat_unread_badge() -> Label: return _chat_unread_badge
func get_chat_panel() -> ChatPanel: return _chat_panel
func is_chat_log_open() -> bool:
	return _is_chat_log_open()
func is_chat_input_editable() -> bool:
	return _is_chat_input_editable()
func is_chat_input_focused() -> bool:
	return _chat_input != null and _chat_input.has_focus()
func get_chat_input_text() -> String: return _chat_input.text if _chat_input != null else ""
func set_chat_input_text(text: String) -> void:
	_queries().set_chat_input_text(text)
func press_chat_send_button() -> bool:
	return _queries().press_chat_send_button()
func get_chat_rendered_lines() -> Array[String]:
	return _chat_panel.get_rendered_lines() if _chat_panel != null else []
func get_chat_unread_count() -> int: return _chat_unread_count

# --- Full-screen inspect overlay ---------------------------------------------
func open_inspect_tile(tile_id: String) -> bool:
	return _overlays().open_inspect_tile(tile_id)
func open_selection_inspect() -> bool:
	return _overlays().open_selection_inspect()
func open_relic_inspect(relic_id: StringName, pickup: Dictionary = {}) -> bool:
	return _overlays().open_relic_inspect(relic_id, pickup)
func open_inspect(target: Dictionary) -> bool:
	return _overlays().open_inspect(target)
func close_inspect() -> void:
	_overlays().close_inspect()
func is_inspect_open() -> bool:
	return _inspect_overlay != null and _inspect_overlay.is_open()
func get_inspect_overlay() -> InspectOverlay:
	_ensure_inspect_overlay()
	return _inspect_overlay
func get_inspect_target() -> Dictionary:
	return _inspect_target.duplicate(true)
func _ensure_inspect_overlay() -> void: _overlays()._ensure_inspect_overlay()
func _on_inspect_closed() -> void: _overlays()._on_inspect_closed()
func _release_inspect_pause() -> void: _overlays()._release_inspect_pause()
func _inspect_disabled_tile_at(point: Vector2) -> bool: return _overlays()._inspect_disabled_tile_at(point)
func _on_menu_tile_inspected(_action: StringName, tile_id: String) -> void: _overlays()._on_menu_tile_inspected(_action, tile_id)
func _on_menu_header_inspected() -> void: _overlays()._on_menu_header_inspected()
func _inspect_targets_deps() -> Dictionary: return _overlays()._inspect_targets_deps()
func _resolve_inspect_target_for_tile(tile_id: String) -> Dictionary: return _overlays()._resolve_inspect_target_for_tile(tile_id)
func _resolve_selection_inspect_target() -> Dictionary: return _overlays()._resolve_selection_inspect_target()

# --- Help Codex overlay ------------------------------------------------------
func open_help(section_id: StringName = &"") -> void:
	_overlays().open_help(section_id)
func close_help() -> void:
	_overlays().close_help()
func is_help_open() -> bool:
	return _help_overlay != null and _help_overlay.is_open()
func get_help_overlay() -> HelpOverlay:
	_ensure_help_overlay()
	return _help_overlay
func _ensure_help_overlay() -> void: _overlays()._ensure_help_overlay()
func _on_help_closed() -> void: _overlays()._on_help_closed()
func _release_help_pause() -> void: _overlays()._release_help_pause()

# --- First-match onboarding hints --------------------------------------------
func _is_multiplayer_hints_context() -> bool:
	if _world != null and is_instance_valid(_world):
		if _world.has_method(&"get_local_team") and _world.has_method(&"get_active_player_ids"):
			return true
	return _chat_client != null and is_instance_valid(_chat_client)
func maybe_show_first_match_hints() -> bool:
	return _onboarding_hints.maybe_show(
		self, _root, onboarding_hints_enabled, _world != null, _is_multiplayer_hints_context()
	)
func _maybe_start_onboarding_hints() -> void: maybe_show_first_match_hints()
func advance_onboarding_hint() -> bool:
	return _onboarding_hints.advance()
func dismiss_onboarding_hints() -> bool:
	return _onboarding_hints.dismiss()
func is_onboarding_hint_active() -> bool:
	return _onboarding_hints.is_active()
func is_onboarding_hint_visible() -> bool:
	return _onboarding_hints.is_visible()
func get_onboarding_hint_index() -> int:
	return _onboarding_hints.get_index()
func get_onboarding_hint_count() -> int:
	return OnboardingHints.get_hint_count(_is_multiplayer_hints_context())
func get_onboarding_hint_text() -> String:
	return _onboarding_hints.get_hint_text()
func get_onboarding_hint_pill() -> Control:
	return _onboarding_hints.get_pill()
func _sync_onboarding_hint_view() -> void: _onboarding_hints.sync_visible(_hud_visible and not _hero_mode_hud_active, _input_blocked)
