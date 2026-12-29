class_name SkirmishHud
extends CanvasLayer
## Skirmish HUD (pass 3e): status HUD (title, resources, minimap, toast,
## restore hint, result overlay) plus ONE integrated paged CommandMenu docked
## in the minimap band. Presentation only: the HUD emits intent signals and
## SkirmishMatch forwards them to the authoritative world. No ScrollContainer
## and no menu above the minimap top.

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
const NO_SELECTION_STATUS: String = "Left-click a unit, building or resource node. Shift+drag box-selects."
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
const OBJECTIVE_TEXT: String = "Destroy the enemy Town Center (red)"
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
var _build_menu_available: bool = false
var _build_mode_id: StringName = &""
var _build_hint_text: String = ""
## Context-cursor hint (transport embark / landing / full ship) mirrored into
## the visible selection detail panel while the cursor context is active.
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


func _ready() -> void:
	_root.theme = WarsOfZurnaTheme.get_theme()
	WarsOfZurnaTheme.bind_text_size_refresh(_root)
	_toast_normal_style = _feedback_toast.get_theme_stylebox("panel")
	_toast_error_style = _make_toast_style()
	_feedback_toast.visible = false
	_result_overlay.visible = false
	_result_details.rematch_requested.connect(_on_result_rematch_pressed)
	_result_details.return_to_menu_requested.connect(_on_result_menu_pressed)
	_result_details.visible = false
	_hud_hidden_hint.visible = false
	_territory_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_territory_panel.expanded_changed.connect(_on_territory_expanded_changed)
	_territory_panel.layout_changed.connect(_apply_territory_panel_layout)
	_territory_panel.configure(_world as Node3D, _local_player_id)
	_setup_resource_column()
	_setup_top_bar()
	_setup_command_layer_widgets()
	_building_thumbnails = IconThumbnailCache.new()
	_building_thumbnails.name = "IconThumbnails"
	add_child(_building_thumbnails)
	_command_menu.set_thumbnail_cache(_building_thumbnails)
	_command_menu.tile_pressed.connect(_on_menu_tile_pressed)
	_command_menu.tile_inspected.connect(_on_menu_tile_inspected)
	_command_menu.header_inspected.connect(_on_menu_header_inspected)
	_command_menu.tab_selected.connect(_on_menu_tab_selected)
	_command_menu.focus_pressed.connect(_on_focus_button_pressed)
	_minimap.resized.connect(_apply_bottom_band_layout)
	_root.resized.connect(_apply_bottom_band_layout)
	_objective_label.text = OBJECTIVE_TEXT
	_apply_resource_view()
	_apply_population_view()
	_apply_feedback_view()
	_apply_result_view()
	_apply_hud_visibility_view()
	_apply_bottom_band_layout.call_deferred()
	_on_menu_dirty()
	refresh_resource_insights()
	if _world != null:
		_preload_building_thumbnails()
		_maybe_start_onboarding_hints()


## Binds the HUD to the skirmish world facade for definition lookups. Safe to
## call before or after _ready().
func configure(world: Node3D) -> void:
	_world = world
	_resource_insights.set_world(world)
	if is_node_ready():
		_territory_panel.configure(_world, _local_player_id)
		_apply_bottom_band_layout()
		_on_menu_dirty()
		refresh_resource_insights()
		_preload_building_thumbnails()
		_maybe_start_onboarding_hints()


## Shared 3D building thumbnail cache (null before _ready()).
func get_building_thumbnail_cache() -> BuildingThumbnailCache:
	return _building_thumbnails


## Warms the 3D thumbnail cache for the player's buildable roster so opening the
## build page swaps in renders without a visible capture delay. No-op headless.
func _preload_building_thumbnails() -> void:
	if _building_thumbnails == null or not _building_thumbnails.is_available():
		return
	# Warm every shipped pre-rendered 3D icon during the loading phase so
	# opening a menu never builds temporary placeholder meshes on the main
	# thread (tiles read instant cached textures).
	for icon_key: StringName in IconThumbnailCache.collect_icon_keys():
		if _building_thumbnails.has_texture(icon_key):
			continue
		if IconThumbnailCache.has_prerendered(icon_key):
			_building_thumbnails.preload_building(icon_key, IconThumbnailCache.definition_for_key(icon_key))
	if _building_thumbnails.get_cached_count() > 0:
		return
	for building_id: StringName in _resolve_buildable_ids():
		var definition: Variant = _lookup_definition(&"get_building_definition", building_id)
		_building_thumbnails.preload_building(building_id, definition)


func _make_toast_style() -> StyleBox:
	var style: StyleBoxFlat = (_toast_normal_style as StyleBoxFlat).duplicate() as StyleBoxFlat
	if style != null:
		style.bg_color = Color(0.165, 0.075, 0.071, 0.95)
		style.border_color = Color(0.878, 0.337, 0.294, 0.92)
	return style if style != null else _toast_normal_style


func _setup_resource_column() -> void:
	return _resource_view()._setup_resource_column()


# --- Input protection --------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not is_node_ready() or _input_blocked or not _hud_visible:
		return
	if event is InputEventKey or event is InputEventAction:
		_handle_shortcut_input(event)
		return
	if event is InputEventMouseMotion and _result_visible:
		# Rich result panels host clickable buttons; let GUI hover reach them
		# (the full-screen backdrop still blocks world input).
		if _result_rich:
			return
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouseButton):
		return
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	var blurred_chat_click: bool = false
	if (
		mouse_event.pressed
		and mouse_event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
		and _chat_input != null and _chat_input.has_focus()
		and not _is_point_over_chat_ui(mouse_event.position)
	):
		_chat_input.release_focus()
		_close_chat_log(true)
		blurred_chat_click = true
	if _result_visible:
		if _result_rich:
			return
		get_viewport().set_input_as_handled()
		return
	if blurred_chat_click and not _is_event_over_gui_control(mouse_event):
		# The click that blurs chat over the world is consumed so it never
		# turns into a stray selection or move order.
		get_viewport().set_input_as_handled()
		return
	if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_RIGHT:
		# Disabled BaseButtons receive no gui_input, so right-click inspect on a
		# dimmed/locked tile is resolved here before the event is swallowed.
		if _inspect_disabled_tile_at(mouse_event.position):
			return
	if _is_point_over_minimap(mouse_event.position):
		return
	if (
		mouse_event.pressed
		and (mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP or mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN)
		and _command_menu.is_visible_in_tree()
		and _command_menu.get_global_rect().has_point(mouse_event.position)
	):
		# Wheel over the integrated menu flips pages instead of zooming camera.
		# Page flips are clamped, so consume the event even at the first/last page.
		_command_menu.turn_page(-1 if mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		get_viewport().set_input_as_handled()
		return
	if _is_event_over_visible_card(mouse_event):
		if _is_event_over_gui_control(mouse_event):
			return
		get_viewport().set_input_as_handled()


## Optional input-action bridge for the combat log: the bottom-right toggle
## button is gone, so the log is opened through the `toggle_combat_log` action
## when the project defines it (and through [method toggle_combat_log]
## directly). Inert otherwise, and never steals keys from chat typing or the
## result overlay.
func _handle_shortcut_input(event: InputEvent) -> void:
	# Any focused text field (chat box, Help search, ...) owns its keystrokes.
	var text_focused: bool = TextFocusGuard.is_text_input_focused(get_viewport())
	# First-match hint card: Enter/click advances, Esc dismisses. Never steals
	# keys while a text field is focused or the result overlay is up.
	if not text_focused and not _result_visible and _onboarding_hints.is_active():
		if _is_onboarding_confirm_event(event):
			advance_onboarding_hint()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel_action"):
			dismiss_onboarding_hints()
			get_viewport().set_input_as_handled()
			return
	# Help Codex shortcut (toggle_help, F1 by default).
	if not text_focused and InputMap.has_action(&"toggle_help") and event.is_action_pressed(&"toggle_help"):
		if is_help_open():
			close_help()
		else:
			open_help()
		get_viewport().set_input_as_handled()
		return
	if _result_visible or not InputMap.has_action(&"toggle_combat_log"):
		return
	if text_focused:
		return
	if event.is_action_pressed(&"toggle_combat_log"):
		toggle_combat_log()
		get_viewport().set_input_as_handled()


func _is_onboarding_confirm_event(event: InputEvent) -> bool:
	return HUD_INPUT_GUARD_SCRIPT.is_confirm_event(event)


func _visible_hit_cards() -> Array:
	return [
		_match_strip, _top_right_bar, _command_menu, _minimap, _feedback_toast,
		_result_overlay, _resource_column, _idle_workers_button, _territory_panel,
		_order_queue_strip, _production_queue_strip,
	]


func _is_event_over_visible_card(mouse_event: InputEventMouseButton) -> bool:
	return HUD_INPUT_GUARD_SCRIPT.is_event_over_visible_card(
		mouse_event, _hud_visible, _visible_hit_cards(), _chat_panel, get_viewport()
	)


func _is_event_over_gui_control(mouse_event: InputEventMouseButton) -> bool:
	return HUD_INPUT_GUARD_SCRIPT.is_event_over_gui_control(_root, get_viewport(), mouse_event)


func _classify_gui_target_at(control: Control, point: Vector2) -> int:
	return HUD_INPUT_GUARD_SCRIPT.classify_gui_target_at(control, point)


func _is_point_over_visible_card(point: Vector2) -> bool:
	return _hud_visible and HUD_INPUT_GUARD_SCRIPT.is_point_over_cards(point, _visible_hit_cards(), _chat_panel)


func _is_point_over_minimap(point: Vector2) -> bool:
	return HUD_INPUT_GUARD_SCRIPT.is_point_over_control(_minimap, point)


func _is_point_over_chat_ui(point: Vector2) -> bool:
	return HUD_INPUT_GUARD_SCRIPT.is_point_over_chat_ui(point, get_viewport(), _chat_box, _chat_panel)


# --- Minimap-band layout -----------------------------------------------------

func get_viewport_size() -> Vector2:
	if is_node_ready() and get_viewport() != null:
		return get_viewport().get_visible_rect().size
	return Vector2(1600.0, 900.0)


func get_bottom_band_metrics() -> Dictionary:
	var viewport_size: Vector2 = get_viewport_size()
	var minimap_rect := Rect2(
		Vector2(20.0, viewport_size.y - DEFAULT_BOTTOM_MARGIN - DEFAULT_BOTTOM_BAND_HEIGHT),
		Vector2(200.0, DEFAULT_BOTTOM_BAND_HEIGHT)
	)
	if is_node_ready() and _minimap != null and _minimap.size.x > 0.0 and _minimap.size.y > 0.0:
		minimap_rect = _minimap.get_global_rect()
	return {
		"top": minimap_rect.position.y,
		"bottom": minimap_rect.end.y,
		"height": minimap_rect.size.y,
		"bottom_margin": viewport_size.y - minimap_rect.end.y,
		"left": minimap_rect.position.x,
		"minimap_right": minimap_rect.end.x,
	}


func _apply_bottom_band_layout() -> void:
	if not is_node_ready():
		return
	var viewport_size: Vector2 = get_viewport_size()
	var minimap_rect: Rect2 = _minimap.get_global_rect() if _minimap.size.x > 0.0 else Rect2(
		Vector2(20.0, viewport_size.y - DEFAULT_BOTTOM_MARGIN - DEFAULT_BOTTOM_BAND_HEIGHT),
		Vector2(200.0, DEFAULT_BOTTOM_BAND_HEIGHT)
	)
	var band_height: float = minimap_rect.size.y
	var band_top_offset: float = minimap_rect.position.y - viewport_size.y
	if _order_queue_strip != null:
		var strip_left: float = minimap_rect.end.x + BAND_GAP
		var strip_bottom: float = band_top_offset - QUEUE_STRIP_GAP
		_order_queue_strip.offset_left = strip_left
		_order_queue_strip.offset_right = minf(strip_left + 640.0, viewport_size.x - DEFAULT_BOTTOM_MARGIN)
		_order_queue_strip.offset_top = strip_bottom - QUEUE_STRIP_HEIGHT
		_order_queue_strip.offset_bottom = strip_bottom
		_order_queue_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if _command_menu != null:
		var menu_left: float = minimap_rect.end.x + BAND_GAP
		var menu_right: float = viewport_size.x - DEFAULT_BOTTOM_MARGIN
		_command_menu.offset_left = menu_left
		_command_menu.offset_right = menu_right
		_command_menu.offset_top = band_top_offset
		_command_menu.offset_bottom = band_top_offset + band_height
		_command_menu.custom_minimum_size = Vector2(maxf(menu_right - menu_left, 0.0), band_height)
		if _production_queue_strip != null:
			var strip_bottom: float = band_top_offset - QUEUE_STRIP_GAP
			if _order_queue_strip != null and _order_queue_strip.visible:
				strip_bottom = _order_queue_strip.offset_top - 4.0
			_production_queue_strip.offset_left = menu_left
			_production_queue_strip.offset_right = menu_right
			_production_queue_strip.offset_top = strip_bottom - QUEUE_STRIP_HEIGHT
			_production_queue_strip.offset_bottom = strip_bottom
			_production_queue_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_apply_resource_stack_layout(minimap_rect, viewport_size)
	_apply_territory_panel_layout()
	_apply_top_band_layout()


## Stacks the resource column and idle-worker button directly above the
## minimap, sharing its left edge. Above-minimap placement keeps the minimap
## pinned bottom-left and the CommandMenu pinned 10 px right of the minimap.
func _apply_resource_stack_layout(minimap_rect: Rect2, viewport_size: Vector2) -> void:
	if _resource_column == null or _idle_workers_button == null:
		return
	var column_left: float = minimap_rect.position.x
	var column_right: float = column_left + RESOURCE_COLUMN_WIDTH
	var stack_bottom: float = minimap_rect.position.y - BAND_GAP
	var idle_top: float = stack_bottom - IDLE_BUTTON_HEIGHT
	_idle_workers_button.offset_left = column_left
	_idle_workers_button.offset_right = column_right
	_idle_workers_button.offset_top = idle_top - viewport_size.y
	_idle_workers_button.offset_bottom = stack_bottom - viewport_size.y
	_idle_workers_button.custom_minimum_size = Vector2(RESOURCE_COLUMN_WIDTH, IDLE_BUTTON_HEIGHT)
	var column_bottom: float = idle_top - IDLE_BUTTON_GAP
	var column_height: float = _resource_column.get_combined_minimum_size().y
	if column_height <= 0.0:
		column_height = maxf(_resource_column.offset_bottom - _resource_column.offset_top, 0.0)
	_resource_column.offset_left = column_left
	_resource_column.offset_right = column_right
	_resource_column.offset_top = column_bottom - column_height - viewport_size.y
	_resource_column.offset_bottom = column_bottom - viewport_size.y
	_resource_column.custom_minimum_size = Vector2(RESOURCE_COLUMN_WIDTH, column_height)


## Keeps the top-right chat log docked under the top-right bar and sizes the
## centred objective strip so it never collides with the top-right controls.
func _apply_top_band_layout() -> void:
	if not is_node_ready() or _top_right_bar == null:
		return
	var viewport_size: Vector2 = get_viewport_size()
	var bar_min: Vector2 = _top_right_bar.get_combined_minimum_size()
	var bar_width: float = maxf(bar_min.x, TOP_RIGHT_BAR_WIDTH)
	var bar_height: float = maxf(bar_min.y, 36.0)
	_top_right_bar.offset_left = -(20.0 + bar_width)
	_top_right_bar.offset_right = -20.0
	var bar_left: float = viewport_size.x - 20.0 - bar_width
	var bar_bottom: float = 16.0 + bar_height
	if _match_strip != null:
		var available_width: float = maxf((bar_left - 16.0 - viewport_size.x * 0.5) * 2.0, 160.0)
		if _objective_kicker != null:
			_objective_kicker.visible = true
			if _match_strip.get_combined_minimum_size().x > available_width:
				_objective_kicker.visible = false
		var strip_width: float = _match_strip.get_combined_minimum_size().x
		if strip_width <= 0.0:
			strip_width = 410.0
		_match_strip.offset_left = -strip_width * 0.5
		_match_strip.offset_right = strip_width * 0.5
	if _chat_panel != null:
		var panel_width: float = minf(CHAT_PANEL_WIDTH, maxf(viewport_size.x - 40.0, 240.0))
		var panel_top: float = bar_bottom + CHAT_PANEL_GAP
		var max_height: float = minf(CHAT_PANEL_MAX_HEIGHT, maxf(viewport_size.y - panel_top - 20.0, 160.0))
		var line_count: int = maxi(_chat_panel.get_rendered_lines().size(), 1)
		var desired_height: float = CHAT_PANEL_BASE_HEIGHT + float(line_count) * CHAT_PANEL_LINE_HEIGHT
		var notice_label: Label = _chat_panel.get_notice_label()
		if notice_label != null and notice_label.is_visible_in_tree() and not notice_label.text.is_empty():
			desired_height += CHAT_PANEL_NOTICE_HEIGHT
		var panel_height: float = clampf(desired_height, CHAT_PANEL_MIN_HEIGHT, max_height)
		_chat_panel.set_band_rect(Rect2(viewport_size.x - 20.0 - panel_width, panel_top, panel_width, panel_height))


# --- Map / resources / population --------------------------------------------

## Match metadata is kept for hosts/tools but no longer rendered as a title or
## subtitle card in the live HUD.
func set_map_name(map_name: String) -> void:
	_map_name_text = map_name if not map_name.strip_edges().is_empty() else DEFAULT_MAP_SUBTITLE


## Compatibility alias for hosts that call the older subtitle name.
func set_map_subtitle(map_name: String) -> void:
	set_map_name(map_name)


func get_map_name() -> String:
	return _map_name_text


func update_resources(wood: int, stone: int, gold: int, food: int = -1) -> void:
	return _resource_view().update_resources(wood, stone, gold, food)


func update_food(food: int) -> void:
	return _resource_view().update_food(food)


func get_food_value() -> int:
	return _food_value


func update_population(used: int, cap: int) -> void:
	return _resource_view().update_population(used, cap)


func _apply_resource_view() -> void:
	return _resource_view()._apply_resource_view()


func _resource_value_for(kind: StringName) -> int:
	return _resource_view()._resource_value_for(kind)


func _apply_population_view() -> void:
	return _resource_view()._apply_population_view()


func get_resource_text() -> String:
	return _resource_text


func get_population_text() -> String:
	return _population_text


func get_resource_icon_texture(resource_key: StringName) -> Texture2D:
	return SkirmishHudIcons.get_icon(StringName("resource.%s" % String(resource_key)))


func get_resource_icons() -> Dictionary:
	var icons: Dictionary = {}
	for key: StringName in [&"wood", &"stone", &"gold", &"food", &"population"]:
		icons[key] = get_resource_icon_texture(key)
	return icons


# --- HUD visibility / controls toggles ---------------------------------------

func set_hud_visible(visible_now: bool) -> void:
	if _hud_visible == visible_now:
		return
	_hud_visible = visible_now
	if is_node_ready():
		_apply_hud_visibility_view()
	hud_visibility_changed.emit(_hud_visible)


func toggle_hud() -> bool:
	set_hud_visible(not _hud_visible)
	return _hud_visible


func is_hud_visible() -> bool:
	return _hud_visible


func get_hud_root() -> Control:
	return _root


func get_hud_hidden_hint() -> Control:
	return _hud_hidden_hint


func get_hud_hidden_hint_text() -> String:
	return HUD_HIDDEN_HINT_TEXT


func set_input_blocked(blocked: bool) -> void:
	_input_blocked = blocked
	if blocked:
		_clear_resource_hover()
		_close_chat_log(true)
	_refresh_chat_input_state()
	_sync_onboarding_hint_view()


func set_controls_visible(visible_now: bool) -> void:
	if _controls_visible == visible_now:
		return
	_controls_visible = visible_now
	if visible_now:
		_combat_log_open = false
	_on_menu_dirty()


func is_controls_card_visible() -> bool:
	return _controls_visible


func _apply_hud_visibility_view() -> void:
	_root.visible = _hud_visible
	_hud_hidden_hint.visible = not _hud_visible
	if not _hud_visible:
		_root.visible = false
		if is_help_open():
			close_help()
		_clear_resource_hover()
		_close_chat_log(true)
		_refresh_chat_input_state()
		_sync_onboarding_hint_view()
		return
	_apply_result_view()
	_refresh_chat_input_state()
	refresh_resource_insights()
	_sync_onboarding_hint_view()


func _apply_result_view() -> void:
	return _result_overlay_api()._apply_result_view()


## Hides the HUD's keyboard-only result prompt while a gamepad was the last
## input device (MatchResultPanel already hides its own prompt + shows the
## controller hint bar); avoids showing both keyboard and gamepad prompts.
func _refresh_result_prompt_visibility() -> void:
	return _result_overlay_api()._refresh_result_prompt_visibility()


## Non-color cue glyph shown above the result title when a colorblind palette
## is active (empty and hidden when colorblind_mode is off).
func _apply_result_cue(glyph: String, color: Color) -> void:
	return _result_overlay_api()._apply_result_cue(glyph, color)


## Non-color cue glyph for the feedback toast (or "" when colorblind_mode is off).
func get_feedback_cue_glyph() -> String:
	return AccessibilityPalette.toast_glyph(_feedback_is_error)


## Effective feedback toast lifetime after reduced_motion is applied.
func get_effective_toast_duration_seconds() -> float:
	return GameSettings.get_effective_toast_seconds()


## Accessibility team cue for the local player's selection chips: glyph,
## shape token and palette color for [param team_id].
func get_team_cue(team_id: int = 1) -> Dictionary:
	return {
		"glyph": AccessibilityPalette.team_glyph(team_id),
		"shape": AccessibilityPalette.team_shape(team_id),
		"color": AccessibilityPalette.team_color(team_id),
	}


# --- Selection summary / context ---------------------------------------------

## Legacy/simple selection API: title, health text and status text only.
func set_selection_summary(title: String, health_text: String, status_text: String) -> void:
	return _selection_view().set_selection_summary(title, health_text, status_text)


func clear_selection_summary() -> void:
	return _selection_view().clear_selection_summary()


## Rich selection snapshot from SkirmishMatch. Keys (all optional):
## `empty`, `kind`, `owner`, `context_key`, `icon_key`, `kicker`, `title`,
## `hp_current`, `hp_max`, `health_text`, `status`, `status_tooltip`,
## `has_own_worker`, `building_id`, `building_entity_id`, `constructed`,
## `build_progress`, `show_focus`, `chips` (Array of {icon_key, unit_id, label}).
func set_selection_context(context: Dictionary) -> void:
	return _selection_view().set_selection_context(context)


func get_selection_title() -> String:
	return _selection_title


func get_selection_health_text() -> String:
	return _selection_health


func get_selection_status_text() -> String:
	return _selection_status


func get_selection_text() -> String:
	if not _selection_present:
		return NO_SELECTION_TITLE
	var parts: Array[String] = [_selection_title]
	if not _selection_health.is_empty():
		parts.append(_selection_health)
	if not _selection_status.is_empty():
		parts.append(_selection_status)
	return "  ·  ".join(parts)


func set_selection_chips(chips: Array, overflow: int = 0) -> void:
	return _selection_view().set_selection_chips(chips, overflow)


func get_selection_chips() -> Array[Control]:
	var result: Array[Control] = []
	if not is_node_ready():
		return result
	for index: int in range(_selection_chips.size()):
		var button: Button = _command_menu.get_tile_button("multi:%d" % index)
		if button != null:
			result.append(button)
	return result


func get_selection_chip_count() -> int:
	return _selection_chips.size()


func get_selection_overflow_count() -> int:
	return _selection_overflow


func get_selection_chip_icon(unit_id: StringName) -> Texture2D:
	return SkirmishHudIcons.get_icon(unit_id)


# --- Build menu API ----------------------------------------------------------

## Contextual build availability: true only while at least one own Worker is
## selected and the match is live. Disabling clears an active build mode.
func set_build_menu_available(available: bool) -> void:
	if _build_menu_available == available:
		return
	_build_menu_available = available
	if not available:
		_build_mode_id = &""
	_on_menu_dirty()


func is_build_menu_available() -> bool:
	return _build_menu_available


func is_build_bar_visible() -> bool:
	return is_node_ready() and _command_menu.is_visible_in_tree() and _command_menu.get_context() == &"worker"


func get_command_menu() -> SkirmishCommandMenu:
	return _command_menu


func get_minimap() -> SkirmishMinimap:
	return _minimap


func is_command_menu_visible() -> bool:
	return is_node_ready() and _command_menu.is_visible_in_tree()


## Legacy alias: the integrated CommandMenu hosts the old selection panel.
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
	_active_tab = tab_id
	_on_menu_dirty()


func get_build_button_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for tile_id: String in _command_menu.get_all_tile_ids():
		if tile_id.begins_with("building."):
			ids.append(StringName(tile_id))
	return ids


func get_build_button(building_id: StringName) -> Button:
	if not is_node_ready():
		return null
	return _command_menu.get_tile_button(String(building_id))


func press_build_button(building_id: StringName) -> bool:
	var button: Button = get_build_button(building_id)
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func set_build_mode_active(building_id: StringName) -> void:
	if _build_mode_id == building_id:
		return
	_build_mode_id = building_id
	_on_menu_dirty()


func is_build_mode_active() -> bool:
	return _build_mode_id != &""


func get_build_mode_id() -> StringName:
	return _build_mode_id


func set_build_hint(text: String) -> void:
	if _build_hint_text == text:
		return
	_build_hint_text = text
	_on_menu_dirty()


func get_build_hint_text() -> String:
	return _build_hint_text


## Sets the context-cursor hint (empty clears it). Presentation only: the hint
## is mirrored into the command menu detail panel so it stays visible even when
## the cursor icon itself is not captured.
func set_context_hint(text: String) -> void:
	var clean: String = text.strip_edges()
	if clean == _context_hint_text:
		return
	_context_hint_text = clean
	_on_menu_dirty()


func get_context_hint_text() -> String:
	return _context_hint_text


## Visible detail hint: the active cursor hint wins over the static fallback.
func _detail_hint(fallback: String) -> String:
	if not _context_hint_text.is_empty():
		return _context_hint_text
	return fallback


## Legacy summary string ("Name\ncost") for the build tile; tiles themselves
## are icon-first and carry cost mini-badges + tooltips.
func get_build_button_text(building_id: StringName) -> String:
	return SkirmishHudFormat.format_build_button_text(_building_display_name(building_id), get_building_cost(building_id))


func get_train_button_text(unit_id: StringName) -> String:
	var definition: Variant = _lookup_definition(&"get_unit_definition", unit_id)
	return SkirmishHudFormat.format_train_button_text(_unit_display_name(unit_id), _effective_unit_cost(unit_id, definition))


func get_tile_button(tile_id: String) -> Button:
	return _command_menu.get_tile_button(tile_id) if is_node_ready() else null


func get_tile_tooltip(tile_id: String) -> String:
	return _command_menu.get_tile_tooltip(tile_id) if is_node_ready() else ""


func get_tile_data(tile_id: String) -> Dictionary:
	if not is_node_ready() or not is_instance_valid(_command_menu):
		return {}
	return _command_menu.get_tile_data(tile_id)


## Active hero skill tab id (&"hero") when an own nation hero is selected
## and the Hero tab is exposed; &"" otherwise.
func get_hero_skill_active_tab_id() -> StringName:
	if not is_node_ready() or not is_instance_valid(_command_menu):
		return &""
	if _command_menu.get_context() != &"hero":
		return &""
	if _command_menu.get_tab_ids().has(&"hero"):
		return &"hero"
	return &""


## Tile ids of the hero skill tiles currently shown on the Hero tab, in
## world order (empty when no hero skill tab is displayed).
func get_hero_skill_tile_ids() -> Array[String]:
	var ids: Array[String] = []
	if not is_node_ready() or not is_instance_valid(_command_menu):
		return ids
	var tiles_raw: Variant = _command_menu.get_view().get("tiles", [])
	if tiles_raw is Array:
		for tile: Variant in tiles_raw as Array:
			if tile is Dictionary and StringName(str((tile as Dictionary).get("action", &""))) == &"hero_skill":
				ids.append(str((tile as Dictionary).get("id", "")))
	return ids


## Ability id encoded in a "hero_skill:<ability_id>" tile id.
func get_hero_skill_tile_ability_id(tile_id: String) -> StringName:
	if not tile_id.begins_with("hero_skill:"):
		return &""
	var data: Dictionary = get_tile_data(tile_id)
	if not data.is_empty() and StringName(str(data.get("ability_id", &""))) != &"":
		return StringName(str(data.get("ability_id", &"")))
	return StringName(tile_id.trim_prefix("hero_skill:"))


## Tile id of the Town Center hero recall tile ("recall_hero") when the
## current own completed Town Center view exposes the Hero tab, else "".
func get_hero_recall_tile_id() -> String:
	if not is_node_ready() or not is_instance_valid(_command_menu):
		return ""
	if _command_menu.get_context() != &"building":
		return ""
	if _command_menu.get_tile_button("recall_hero") != null:
		return "recall_hero"
	var tabs: Array[Dictionary] = _building_tabs(_selected_building_info())
	for tab: Dictionary in tabs:
		if StringName(str(tab.get("id", &""))) == &"hero":
			return "recall_hero"
	return ""


func get_building_cost(building_id: StringName) -> Dictionary:
	var definition: Variant = _lookup_definition(&"get_building_definition", building_id)
	if definition != null and definition.has_method("get_cost"):
		var cost: Variant = definition.call("get_cost")
		if cost is Dictionary:
			return (cost as Dictionary).duplicate()
	return {}


# --- Train options -----------------------------------------------------------

## Feeds the selected building's training roster; the Train tab appears only
## for a constructed own building with a non-empty roster.
func show_train_options(building: Variant) -> void:
	var trains_list: Array[StringName] = []
	if building != null and _is_object_alive(building) and bool(building.call("is_constructed")):
		var definition: Variant = building.call("get_definition")
		if definition != null:
			var trains: Variant = definition.get("trains")
			if trains is Array:
				for unit_id: Variant in trains as Array:
					var parsed_id: StringName = StringName(str(unit_id))
					if _is_unit_ownable(parsed_id):
						trains_list.append(parsed_id)
	var changed: bool = building != _train_building or trains_list != _train_ids
	_train_building = building
	_train_ids = trains_list
	if not changed:
		_on_menu_dirty()
		return
	_train_queue = []
	_train_progress = 0.0
	_train_queue_text = "Queue empty"
	_production_queue_building_id = 0
	if _production_queue_strip != null:
		_production_queue_strip.set_queue([], 0.0, 0, {})
	_on_menu_dirty()


## True for shared units and the local player's own nation-unique units.
func _is_unit_ownable(unit_id: StringName) -> bool:
	var owner_nation: NationDefinition = NationRegistry.get_item_owner_nation(unit_id)
	if owner_nation == null:
		return true
	var own_raw: Variant = _world_call(&"get_player_nation_id", [_local_player_id])
	if own_raw == null:
		return true
	return StringName(str(own_raw)) == owner_nation.nation_id


func get_train_button_ids() -> Array[StringName]:
	return _train_ids.duplicate()


func get_train_button(unit_id: StringName) -> Button:
	if not is_node_ready():
		return null
	return _command_menu.get_tile_button(String(unit_id))


func press_train_button(unit_id: StringName) -> bool:
	var button: Button = get_train_button(unit_id)
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func is_train_panel_visible() -> bool:
	return is_node_ready() and _command_menu.is_visible_in_tree() and _command_menu.get_active_tab() == &"train"


func update_training_queue(queue: Array, progress: float) -> void:
	var next_queue: Array = queue.duplicate(true)
	var next_progress: float = clampf(progress, 0.0, 1.0) if not next_queue.is_empty() else 0.0
	var building_id: int = 0
	if _train_building != null and is_instance_valid(_train_building):
		var raw_id: Variant = _train_building.get("entity_id")
		if raw_id is int or raw_id is float:
			building_id = int(raw_id)
	if building_id <= 0:
		building_id = int(_selected_building_info().get("entity_id", 0))
	if next_queue == _train_queue and is_equal_approx(next_progress, _train_progress) and building_id == _production_queue_building_id:
		return
	_train_queue = next_queue
	_train_progress = next_progress
	var names: Dictionary = {}
	for unit_id: StringName in _train_ids:
		names[unit_id] = _unit_display_name(unit_id)
	_train_queue_text = SkirmishHudFormat.format_short_queue_text(_train_queue, _train_progress, names)
	_production_queue_building_id = building_id
	if _production_queue_strip != null:
		_production_queue_strip.set_queue(_train_queue, _train_progress, building_id, names)
	_apply_bottom_band_layout()
	_on_menu_dirty()


func get_queue_text() -> String:
	return _train_queue_text


func get_progress_value() -> float:
	return _train_progress


# --- Worker actions: specialization + drill ----------------------------------

func show_worker_actions(spec_options: Array, drill_options: Array) -> void:
	var next_specs: Array[Dictionary] = []
	for option: Variant in spec_options:
		if option is Dictionary:
			next_specs.append((option as Dictionary).duplicate(true))
	var next_drills: Array[Dictionary] = []
	for option: Variant in drill_options:
		if option is Dictionary:
			next_drills.append((option as Dictionary).duplicate(true))
	if next_specs == _spec_options and next_drills == _drill_options:
		return
	_spec_options = next_specs
	_drill_options = next_drills
	_on_menu_dirty()


func get_specialize_button_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for option: Dictionary in _spec_options:
		ids.append(StringName(str(option.get("spec_id", &""))))
	return ids


func get_specialize_button(spec_id: StringName) -> Button:
	if not is_node_ready():
		return null
	return _command_menu.get_tile_button("spec:%s" % String(spec_id))


func press_specialize_button(spec_id: StringName) -> bool:
	var button: Button = get_specialize_button(spec_id)
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


## Specialize tiles currently materialized on the active Worker page.
func get_specialize_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	if not is_node_ready():
		return buttons
	for spec_id: StringName in get_specialize_button_ids():
		var button: Button = get_specialize_button(spec_id)
		if button != null:
			buttons.append(button)
	return buttons


## Legacy label ("Farmer · +60% wood") from the live specialize options.
func get_specialize_button_text(spec_id: StringName) -> String:
	for option: Dictionary in _spec_options:
		if StringName(str(option.get("spec_id", &""))) == spec_id:
			return SkirmishHudFormat.format_specialize_button_text(
				str(option.get("display_name", String(spec_id))),
				str(option.get("bonus_summary", ""))
			)
	return ""


## Drill tiles currently materialized on the active Worker page.
func get_drill_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	if not is_node_ready():
		return buttons
	for option: Dictionary in _drill_options:
		var button: Button = _command_menu.get_tile_button(_drill_tile_id(option))
		if button != null:
			buttons.append(button)
	return buttons


## Legacy label ("Drill Swordsman · Barracks (36 wood, 12 gold)") from options.
func get_drill_button_text(building_entity_id: int, unit_id: StringName) -> String:
	for option: Dictionary in _drill_options:
		if int(option.get("building_entity_id", 0)) != building_entity_id:
			continue
		if StringName(str(option.get("unit_id", &""))) != unit_id:
			continue
		var raw_cost: Variant = option.get("cost", {})
		var cost: Dictionary = raw_cost as Dictionary if raw_cost is Dictionary else {}
		return SkirmishHudFormat.format_drill_button_text(
			str(option.get("unit_name", String(unit_id))),
			str(option.get("building_name", "")),
			cost
		)
	return ""


func _drill_tile_id(option: Dictionary) -> String:
	return "drill:%d:%s" % [int(option.get("building_entity_id", 0)), String(option.get("unit_id", &""))]


func get_drill_options() -> Array[Dictionary]:
	return _drill_options.duplicate(true)


func get_drill_button(building_entity_id: int, unit_id: StringName) -> Button:
	if not is_node_ready():
		return null
	return _command_menu.get_tile_button("drill:%d:%s" % [building_entity_id, String(unit_id)])


func press_drill_button(building_entity_id: int, unit_id: StringName) -> bool:
	var button: Button = get_drill_button(building_entity_id, unit_id)
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


# --- Progression snapshots (building-hosted; no global controls) -------------

func update_age_status(status: Dictionary) -> void:
	var status_sig: String = "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		str(status.get("current_age_id", _current_age_id)), str(status.get("current_age_name", _current_age_name)),
		str(status.get("next_age_id", _next_age_id)), str(status.get("next_age_name", _next_age_name)),
		str(status.get("advancing", _age_advancing)), str(status.get("progress", _age_progress)),
		str(status.get("remaining", _age_remaining)), str(status.get("cost_text", _age_cost_text)),
		str(status.get("can_advance", _age_can_advance)), str(status.get("block_reason_text", _age_block_text)),
		str(status.get("advance_visible", _age_advance_visible)), str(status.get("cost", _age_cost)),
		str(status.get("host_building_id", "")),
	]
	if status_sig == _age_status_signature:
		return
	_age_status_signature = status_sig
	var age_id: Variant = status.get("current_age_id", _current_age_id)
	if age_id != null and StringName(str(age_id)) != &"":
		_current_age_id = StringName(str(age_id))
	var age_name: String = str(status.get("current_age_name", _current_age_name)).strip_edges()
	if not age_name.is_empty():
		_current_age_name = age_name
	_next_age_id = StringName(str(status.get("next_age_id", String(_next_age_id))))
	_next_age_name = str(status.get("next_age_name", _next_age_name)).strip_edges()
	_age_advancing = bool(status.get("advancing", _age_advancing))
	_age_progress = clampf(float(status.get("progress", _age_progress)), 0.0, 1.0)
	_age_remaining = maxf(float(status.get("remaining", _age_remaining)), 0.0)
	_age_cost_text = str(status.get("cost_text", _age_cost_text)).strip_edges()
	var raw_cost: Variant = status.get("cost", null)
	if raw_cost is Dictionary:
		_age_cost = (raw_cost as Dictionary).duplicate()
	elif _age_cost.is_empty() and not _age_cost_text.is_empty():
		_age_cost = {}
	_age_can_advance = bool(status.get("can_advance", _age_can_advance))
	_age_block_text = str(status.get("block_reason_text", _age_block_text)).strip_edges()
	if status.has("advance_visible"):
		_age_advance_visible = bool(status.get("advance_visible"))
	_on_menu_dirty()


func get_current_age_name() -> String:
	return _current_age_name


func get_current_age_id() -> StringName:
	return _current_age_id


func get_next_age_name() -> String:
	return _next_age_name


func is_age_advancing() -> bool:
	return _age_advancing


func get_age_progress_value() -> float:
	return _age_progress


func get_age_icon_key() -> StringName:
	if _next_age_id != &"" and SkirmishHudIcons.is_known_key(_next_age_id):
		return _next_age_id
	if _current_age_id != &"" and SkirmishHudIcons.is_known_key(_current_age_id):
		return _current_age_id
	return &"age.outpost"


func press_age_button() -> bool:
	if not is_node_ready():
		return false
	var tile_id: String = _age_tile_id()
	var button: Button = _command_menu.get_tile_button(tile_id)
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func current_age_button_text() -> String:
	if _age_advancing:
		var target_name: String = _next_age_name if not _next_age_name.is_empty() else "Advancing"
		return "%s %d%%" % [target_name, int(round(_age_progress * 100.0))]
	return _current_age_name


func get_age_tile_id() -> String:
	return _age_tile_id()


func _age_tile_id() -> String:
	if _next_age_id != &"":
		return "age:%s" % String(_next_age_id)
	return "age:max"


## Research snapshot: `entries` each carry tech_id, display_name, description,
## cost, cost_text, status (researched/active/available/locked), status_text,
## host_building_id, icon_key. Research tiles are shown only inside the host
## building's Research tab.
func update_research_snapshot(snapshot: Dictionary) -> void:
	var snapshot_sig: String = str(snapshot)
	if snapshot_sig == _research_snapshot_signature:
		return
	_research_snapshot_signature = snapshot_sig
	_research_active_id = StringName(str(snapshot.get("active_id", &"")))
	_research_active_name = str(snapshot.get("active_name", "")).strip_edges()
	_research_active_progress = clampf(float(snapshot.get("active_progress", 0.0)), 0.0, 1.0)
	_research_active_remaining = maxf(float(snapshot.get("active_remaining", 0.0)), 0.0)
	var raw_entries: Variant = snapshot.get("entries", [])
	_research_entries.clear()
	if raw_entries is Array:
		for raw_entry: Variant in raw_entries as Array:
			if raw_entry is Dictionary:
				_research_entries.append((raw_entry as Dictionary).duplicate(true))
	_on_menu_dirty()


func get_research_row_ids_for_building(building_id: StringName) -> Array[StringName]:
	return _host_building_tech_ids(building_id)


func press_research_tile(tech_id: StringName) -> bool:
	if not is_node_ready():
		return false
	var button: Button = _command_menu.get_tile_button(String(tech_id))
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func get_active_research_text() -> String:
	if _research_active_id == &"":
		return ""
	return _research_active_name


# --- Building upgrade (shown only in the selected building's Upgrade tab) ----

## Legacy single-option entry point (also used before the world exposes
## [code]get_upgrade_options[/code]). [param target_id] and [param time_seconds]
## are optional so existing callers keep working; when omitted the target id is
## resolved from the display name and the time from the world.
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
	return _upgrade_state().show_upgrade_option(building_entity_id, target_name, cost, upgrading, progress, reason_text, target_id, time_seconds)


## Multi-option entry point for worlds exposing [code]get_upgrade_options[/code]
## (stone walls list gate and tower conversions, wooden walls list gate only).
## Each entry follows the world contract: option_id, target_id, name, cost,
## time, available, reason. Malformed entries are skipped.
func show_upgrade_options(
	building_entity_id: int,
	options: Array,
	upgrading: bool = false,
	progress: float = 0.0,
	active_target_id: StringName = &""
) -> void:
	return _upgrade_state().show_upgrade_options(building_entity_id, options, upgrading, progress, active_target_id)


func hide_upgrade_option() -> void:
	return _upgrade_state().hide_upgrade_option()


func get_upgrade_button() -> Button:
	if not is_node_ready():
		return null
	return _command_menu.get_tile_button("upgrade")


func get_upgrade_button_text() -> String:
	return _upgrade_text


func get_upgrade_entity_id() -> int:
	return _upgrade_entity_id if _upgrade_visible else 0


func is_upgrade_option_visible() -> bool:
	return _upgrade_visible


func press_upgrade_button() -> bool:
	var button: Button = get_upgrade_button()
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


## Tile ids of the currently rendered upgrade options ("upgrade" is always the
## primary option; extra options use "upgrade:<option key>").
func get_upgrade_tile_ids() -> Array[String]:
	var ids: Array[String] = []
	for tile_id: Variant in _upgrade_tile_options.keys():
		ids.append(String(tile_id))
	return ids


func get_upgrade_tile_target_id(tile_id: String = "upgrade") -> StringName:
	var option: Dictionary = _upgrade_tile_options.get(tile_id, {}) as Dictionary
	return option.get("target_id", &"") as StringName


func get_upgrade_option_count() -> int:
	return _upgrade_tile_options.size()


func get_upgrade_tile_text(tile_id: String = "upgrade") -> String:
	var option: Dictionary = _upgrade_tile_options.get(tile_id, {}) as Dictionary
	if option.is_empty():
		return _upgrade_text
	if _upgrade_upgrading and _is_active_upgrade_option(option):
		return "Upgrading → %s  %d%%" % [
			str(option.get("name", "Upgrade")), int(round(_upgrade_progress * 100.0)),
		]
	return "Upgrade → %s (%s)" % [
		str(option.get("name", "Upgrade")),
		SkirmishHudFormat.format_compact_cost(option.get("cost", {}) as Dictionary),
	]


func _normalize_upgrade_option(raw: Dictionary) -> Dictionary:
	return _upgrade_state()._normalize_upgrade_option(raw)


func _apply_upgrade_state(
	building_entity_id: int,
	entries: Array[Dictionary],
	upgrading: bool,
	progress: float,
	active_target_id: StringName
) -> void:
	return _upgrade_state()._apply_upgrade_state(building_entity_id, entries, upgrading, progress, active_target_id)


func _upgrade_time_from_world(building_entity_id: int) -> float:
	return _upgrade_state()._upgrade_time_from_world(building_entity_id)


# --- Combat log (paged inside the CommandMenu) -------------------------------

## Replaces the combat-log entries (keeps the newest 8).
func update_combat_log(entries: Array) -> void:
	var next_texts: Array[String] = []
	var next_categories: Array[StringName] = []
	for raw_entry: Variant in entries:
		if raw_entry is Dictionary:
			var entry: Dictionary = raw_entry as Dictionary
			var text: String = str(entry.get("text", "")).strip_edges()
			if text.is_empty():
				continue
			next_texts.append(text)
			next_categories.append(StringName(str(entry.get("category", &"general"))))
		else:
			var plain: String = str(raw_entry).strip_edges()
			if plain.is_empty():
				continue
			next_texts.append(plain)
			next_categories.append(&"general")
	while next_texts.size() > MAX_COMBAT_LOG_ENTRIES:
		next_texts.pop_front()
		next_categories.pop_front()
	if next_texts == _combat_log_entry_texts and next_categories == _combat_log_entry_categories:
		return
	_combat_log_entry_texts = next_texts
	_combat_log_entry_categories = next_categories
	if _combat_log_open:
		_on_menu_dirty()


func is_combat_log_open() -> bool:
	return _combat_log_open


func set_combat_log_open(open: bool) -> void:
	if _combat_log_open == open:
		return
	_combat_log_open = open
	if open:
		_controls_visible = false
		_close_chat_log(true)
	_on_menu_dirty()
	combat_log_toggled.emit(_combat_log_open)


func toggle_combat_log() -> bool:
	set_combat_log_open(not _combat_log_open)
	return _combat_log_open


func close_secondary_panel() -> bool:
	if is_inspect_open():
		close_inspect()
		return true
	if _is_chat_log_open():
		_close_chat_log(true)
		return true
	if _combat_log_open:
		set_combat_log_open(false)
		return true
	return false


## Legacy compat: closes the in-menu combat log panel.
func close_research_panel() -> bool:
	return close_secondary_panel()


func get_combat_log_entry_texts() -> Array[String]:
	return _combat_log_entry_texts.duplicate()


# --- Focus button / feedback / result ----------------------------------------

func get_focus_button() -> Button:
	if not is_node_ready():
		return null
	return _command_menu.get_focus_button()


func get_focus_button_text() -> String:
	return FOCUS_BUTTON_TEXT


func press_focus_button() -> bool:
	var button: Button = get_focus_button()
	if button == null or not button.visible or button.disabled:
		return false
	button.pressed.emit()
	return true


func _on_focus_button_pressed() -> void:
	focus_button_pressed.emit()


func show_feedback(message: String, is_error: bool = false) -> void:
	return _result_overlay_api().show_feedback(message, is_error)


func _apply_feedback_view() -> void:
	return _result_overlay_api()._apply_feedback_view()


func get_feedback_text() -> String:
	return _feedback_text


func is_feedback_error() -> bool:
	return _feedback_is_error


func is_feedback_visible() -> bool:
	return _feedback_toast != null and _feedback_toast.visible


func _schedule_feedback_clear(sequence: int) -> void:
	return _result_overlay_api()._schedule_feedback_clear(sequence)


func _on_feedback_timeout(sequence: int) -> void:
	return _result_overlay_api()._on_feedback_timeout(sequence)


# --- Command layer: queue strip + under-attack alert ------------------------

func _setup_command_layer_widgets() -> void:
	return _command_layer()._setup_command_layer_widgets()


## Replaces the selected unit's pending order strip (empty entries hide it).
func set_order_queue_entries(entries: Array, unit_label: String = "") -> void:
	return _command_layer().set_order_queue_entries(entries, unit_label)


func get_order_queue_strip() -> OrderQueueStrip:
	return _order_queue_strip


func get_production_queue_strip() -> ProductionQueueStrip:
	return _production_queue_strip


func _on_production_queue_chip_cancel(index: int) -> void:
	return _command_layer()._on_production_queue_chip_cancel(index)


## Requests canceling every queued production entry, newest first so each
## index remains valid as the authoritative queue shrinks.
func _on_production_queue_clear_requested() -> void:
	return _command_layer()._on_production_queue_clear_requested()


## Presses the production queue strip's Clear button; false while hidden/disabled.
func press_production_queue_clear() -> bool:
	if _production_queue_strip == null:
		return false
	return _production_queue_strip.press_clear()


## Highlights the active formation tile in the Orders tab.
func set_current_formation(formation: StringName) -> void:
	return _command_layer().set_current_formation(formation)


func get_current_formation() -> StringName:
	return _current_formation


## Live cycle hotkey label for stance tiles ("" when unbound/unavailable).
func get_stance_cycle_key() -> String:
	return HelpContentBuilder.get_action_keys_text(&"cycle_stance", "")


## Stance selection snapshot supplied by SkirmishMatch in the selection context:
## `{supported, stance, mixed}`. Unsupported worlds expose no stance tiles.
func _stance_context() -> Dictionary:
	return _command_layer()._stance_context()


## Shows the transient under-attack toast for an aggregated world alert.
func show_under_attack_alert(position: Vector3, severity: StringName = &"unit", entity_name: String = "") -> void:
	return _command_layer().show_under_attack_alert(position, severity, entity_name)


## Decrements the alert timer (called from _process and tests).
func advance_under_attack_alert(delta: float) -> void:
	return _command_layer().advance_under_attack_alert(delta)


func _apply_under_attack_view() -> void:
	return _command_layer()._apply_under_attack_view()


func is_under_attack_alert_visible() -> bool:
	return _under_attack_toast != null and _under_attack_toast.visible


func get_under_attack_alert_text() -> String:
	return _under_attack_text


func get_under_attack_alert_remaining() -> float:
	return _under_attack_remaining


func get_under_attack_alert_position() -> Vector3:
	return _under_attack_position


func get_under_attack_alert_severity() -> StringName:
	return _under_attack_severity


func get_under_attack_toast() -> PanelContainer:
	return _under_attack_toast


## Legacy compact result (custom title/message, no detailed stats/buttons).
func show_result(title: String, message: String) -> void:
	return _result_overlay_api().show_result(title, message)


## Rich match result built from the authoritative snapshot via MatchResultModel.
func show_match_result(snapshot: Dictionary) -> void:
	return _result_overlay_api().show_match_result(snapshot)


func hide_result() -> void:
	return _result_overlay_api().hide_result()


func is_result_visible() -> bool:
	return _result_visible


func is_result_rich() -> bool:
	return _result_visible and _result_rich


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


## Emits [signal result_rematch_requested] if the Rematch button is clickable.
func press_result_rematch() -> bool:
	return _result_overlay_api().press_result_rematch()


## Emits [signal result_menu_requested] if Return to Menu is clickable.
func press_result_return_to_menu() -> bool:
	return _result_overlay_api().press_result_return_to_menu()


func _on_result_rematch_pressed() -> void:
	return _result_overlay_api()._on_result_rematch_pressed()


func _on_result_menu_pressed() -> void:
	return _result_overlay_api()._on_result_menu_pressed()


func get_result_title() -> String:
	return _result_title


func get_result_message() -> String:
	return _result_message


func get_result_prompt_text() -> String:
	return _result_prompt_text


func get_result_overlay() -> Control:
	return _result_overlay


# --- Territory HUD widget ----------------------------------------------------

func get_territory_panel() -> TerritoryHudPanel:
	return _territory_panel if is_node_ready() else null


func is_territory_hud_visible() -> bool:
	return is_node_ready() and _territory_panel != null and _territory_panel.is_active()


## True when the full territory card is expanded (collapsed by default).
func is_territory_panel_expanded() -> bool:
	return is_node_ready() and _territory_panel != null and _territory_panel.is_expanded()


func set_territory_panel_expanded(expanded: bool) -> void:
	return _command_layer().set_territory_panel_expanded(expanded)


func get_territory_toggle_button() -> Button:
	return _territory_panel.get_toggle_button() if is_node_ready() and _territory_panel != null else null


func _on_territory_expanded_changed(_expanded: bool) -> void:
	return _command_layer()._on_territory_expanded_changed(_expanded)


func _apply_territory_panel_layout() -> void:
	return _command_layer()._apply_territory_panel_layout()


func get_territory_view() -> Dictionary:
	return _territory_panel.get_view() if is_node_ready() else {}


## Re-reads territory state immediately (called on world territory signals).
func refresh_territory_hud() -> void:
	return _command_layer().refresh_territory_hud()


func set_territory_auto_process(enabled: bool) -> void:
	if is_node_ready() and _territory_panel != null:
		_territory_panel.set_auto_process(enabled)


# --- Integrated CommandMenu view builder -------------------------------------

func begin_menu_batch() -> void:
	_menu_batch_depth += 1


func end_menu_batch() -> void:
	if _menu_batch_depth > 0:
		_menu_batch_depth -= 1
	if _menu_batch_depth == 0 and _menu_batch_dirty:
		_menu_batch_dirty = false
		_refresh_command_menu()


func is_menu_batch_active() -> bool:
	return _menu_batch_depth > 0


func _on_menu_dirty() -> void:
	if _menu_batch_depth > 0:
		_menu_batch_dirty = true
		return
	_refresh_command_menu()


func _refresh_command_menu() -> void:
	_menu_state().refresh_command_menu()


## Cheap fingerprint of the HUD-side state that feeds the command menu view.
func _menu_state_signature() -> String:
	return _menu_state().menu_state_signature()


func _train_building_signature() -> String:
	return _menu_state().train_building_signature()


func _hero_skills_probe_signature(entries: Array[Dictionary], mounted: bool) -> String:
	return _menu_state().hero_skills_probe_signature(entries, mounted)


## World-side reads that affect command-menu tiles but do not flow through a
## HUD setter (unlock gates, prerequisites, dynamic costs, cancel previews).
func _menu_world_probe(context: StringName) -> String:
	return _menu_state().menu_world_probe(context)


func _world_owned_buildings_digest(args: Array) -> String:
	return _menu_state().world_owned_buildings_digest(args)


func _menu_input_signature(context: StringName) -> String:
	return _menu_state().menu_input_signature(context)


func _resolve_context() -> StringName:
	return _menu_state().resolve_context()


func _context_key_for(context: StringName) -> String:
	return _menu_state().context_key_for(context)


func _selected_building_info() -> Dictionary:
	return _menu_state().selected_building_info()
func _build_header() -> Dictionary:
	return _selection_view()._build_header()


## Short garrison line for the building selection-card header, e.g.
## "Garrison 2 / 10 · Alarm active" (drops the calm countdown suffix).
func _compact_garrison_header_status(status: String) -> String:
	return _menu_state().compact_garrison_header_status(status)


func _parse_health_numbers(text: String) -> Array[float]:
	return _menu_state().parse_health_numbers(text)


func _build_mode_header(icon_key: StringName, kicker: String, title: String, status: String) -> Dictionary:
	return _menu_state().build_mode_header(icon_key, kicker, title, status)


func _make_tab(tab_id: StringName, icon_key: StringName, tooltip: String) -> Dictionary:
	return _menu_state().make_tab(tab_id, icon_key, tooltip)


func _controls_tab_button() -> Button:
	return _menu_state().controls_tab_button()


func _host_building_tech_ids(building_id: StringName) -> Array[StringName]:
	return _menu_state().host_building_tech_ids(building_id)


func _age_host_building_id() -> StringName:
	return _menu_state().age_host_building_id()


func _building_tabs(info: Dictionary) -> Array[Dictionary]:
	return _menu_state().building_tabs(info)


func _worker_tabs() -> Array[Dictionary]:
	return _menu_state().worker_tabs()
func _build_menu_view(context: StringName = &"") -> Dictionary:
	return _menu_views()._build_menu_view(context)


## Builds all tab contents once so the command menu can render them side by side
## as framed HUD sections (no tab switching). The focused/active section is
## copied into legacy view fields for HUD compatibility helpers.
func _build_sectioned_view(context: StringName, view: Dictionary) -> Dictionary:
	return _menu_views()._build_sectioned_view(context, view)

func _tab_ids(tabs: Array[Dictionary]) -> Array[StringName]:
	return _menu_views()._tab_ids(tabs)


func _fill_worker_view(view: Dictionary) -> Dictionary:
	return _menu_views()._fill_worker_view(view)


func _make_plant_sapling_tile() -> Dictionary:
	return _menu_views()._make_plant_sapling_tile()


## Worker "Plant" tab: one ground-target action that enters the plant-sapling
## command cursor mode (nearest selected Worker walks to the spot; neutral
## sapling; food cost; 3 minute growth).
func _fill_plant_tab(view: Dictionary) -> Dictionary:
	return _menu_views()._fill_plant_tab(view)


func press_plant_sapling_button() -> bool:
	if not is_node_ready():
		return false
	var button: Button = _command_menu.get_tile_button("order:plant_sapling")
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func _fill_build_tab(view: Dictionary) -> Dictionary:
	return _menu_views()._fill_build_tab(view)


func _fill_worker_tab(view: Dictionary) -> Dictionary:
	return _menu_views()._fill_worker_tab(view)


func _string_ids(ids: Array) -> Array[String]:
	return _menu_views()._string_ids(ids)


func _fill_building_view(view: Dictionary) -> Dictionary:
	return _menu_building_view()._fill_building_view(view)


func _garrison_state_for_host(entity_id: int, building_id: StringName = &"") -> Dictionary:
	return _menu_building_view()._garrison_state_for_host(entity_id, building_id)


func _fill_garrison_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	return _menu_building_view()._fill_garrison_tab(view, info)


func press_garrison_alarm_tile() -> bool:
	var button: Button = _command_menu.get_tile_button(GarrisonAlarmRules.get_tile_id())
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func get_garrison_tile_label() -> String:
	var tile: Dictionary = get_tile_data(GarrisonAlarmRules.get_tile_id())
	return String(tile.get("name", "")) if not tile.is_empty() else ""


func get_garrison_status_text() -> String:
	var tile: Dictionary = get_tile_data(GarrisonAlarmRules.get_tile_id())
	return String(tile.get("state_text", "")) if not tile.is_empty() else ""


func _hero_recall_supported() -> bool:
	return _menu_building_view()._hero_recall_supported()


func _hero_recall_snapshot() -> Dictionary:
	return _menu_building_view()._hero_recall_snapshot()


func _hero_recall_cost(raw: Variant) -> Dictionary:
	return _menu_building_view()._hero_recall_cost(raw)


func _hero_recall_missing_text(missing: Variant, cost: Dictionary) -> String:
	return _menu_building_view()._hero_recall_missing_text(missing, cost)


func _fill_hero_recall_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	return _menu_building_view()._fill_hero_recall_tab(view, info)


func _fill_building_card(view: Dictionary, info: Dictionary) -> Dictionary:
	return _menu_building_view()._fill_building_card(view, info)


func _fill_building_progress_view(view: Dictionary) -> Dictionary:
	return _menu_building_view()._fill_building_progress_view(view)


func _fill_train_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	return _menu_building_view()._fill_train_tab(view, info)


func _find_research_entry(tech_id: StringName) -> Dictionary:
	return _menu_building_view()._find_research_entry(tech_id)


func _synthesize_research_entry(tech_id: StringName) -> Dictionary:
	return _menu_building_view()._synthesize_research_entry(tech_id)


func _fill_research_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	return _menu_building_view()._fill_research_tab(view, info)


func _fill_age_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	return _menu_building_view()._fill_age_tab(view, info)


func _fill_upgrade_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	return _menu_building_view()._fill_upgrade_tab(view, info)


func _build_upgrade_tile(option: Dictionary, tile_id: String, entity_id: int) -> Dictionary:
	return _menu_building_view()._build_upgrade_tile(option, tile_id, entity_id)


func _resolve_upgrade_entries(info: Dictionary) -> Array[Dictionary]:
	return _upgrade_state()._resolve_upgrade_entries(info)


func _world_has_upgrade_options() -> bool:
	return _world != null and is_instance_valid(_world) and _world.has_method(&"get_upgrade_options")


func _fetch_world_upgrade_options(entity_id: int) -> Array[Dictionary]:
	return _upgrade_state()._fetch_world_upgrade_options(entity_id)


func _upgrade_option_tile_id(option: Dictionary, index: int, used_ids: Array[String]) -> String:
	return _upgrade_state()._upgrade_option_tile_id(option, index, used_ids)


func _is_active_upgrade_option(option: Dictionary) -> bool:
	return _upgrade_state()._is_active_upgrade_option(option)


func _lifecycle_block_text(reason: StringName) -> String:
	return _upgrade_state()._lifecycle_block_text(reason)


func _upgrade_reason_text(reason_code: StringName, fallback_text: String = "") -> String:
	return _upgrade_state()._upgrade_reason_text(reason_code, fallback_text)


func _upgrade_icon_key(target_id: StringName, target_name: String) -> StringName:
	return _upgrade_state()._upgrade_icon_key(target_id, target_name)


func _fill_multi_view(view: Dictionary) -> Dictionary:
	return _menu_views()._fill_multi_view(view)


## Orders tab for own multi-unit selections: attack-move, patrol, stop and the
## four command formations. Tiles emit intent signals only.
func _fill_multi_orders_tab(view: Dictionary) -> Dictionary:
	return _menu_views()._fill_multi_orders_tab(view)


## Body rows for an identity card: every status line after the first, since
## the identity header already shows the first line (tooltip has the full text).
func _card_body_lines(raw_status: String, fallback: String) -> Array[String]:
	return _menu_views()._card_body_lines(raw_status, fallback)


func _hero_skills_supported() -> bool:
	return _hero_view()._hero_skills_supported()


## Selected entity id when the selection holds exactly one own living nation
## hero (the world's hero for the local player); 0 otherwise.
func _selection_hero_entity_id() -> int:
	return _hero_view()._selection_hero_entity_id()


func _is_own_hero_selected() -> bool:
	return _selection_hero_entity_id() > 0


func _hero_skill_entries() -> Array[Dictionary]:
	return _hero_view()._hero_skill_entries()


func _hero_mounted() -> bool:
	return _hero_view()._hero_mounted()


func _hero_skill_signature(entries: Array[Dictionary], mounted: bool) -> String:
	return _hero_view()._hero_skill_signature(entries, mounted)


func _hero_tabs() -> Array[Dictionary]:
	return _hero_view()._hero_tabs()


func _fill_hero_view(view: Dictionary) -> Dictionary:
	return _hero_view()._fill_hero_view(view)


func _build_hero_skill_tile(entry: Dictionary, mounted: bool) -> Dictionary:
	return _hero_view()._build_hero_skill_tile(entry, mounted)


func _fill_hero_skills_tab(view: Dictionary, skills: Array[Dictionary]) -> Dictionary:
	return _hero_view()._fill_hero_skills_tab(view, skills)


func _refresh_hero_skill_tiles_if_changed() -> void:
	return _hero_view()._refresh_hero_skill_tiles_if_changed()


## "Inside: 2 × Militia, 1 × Archer" manifest for ship cargo.
func _ship_cargo_manifest_text(ship_entity_id: int) -> String:
	return _menu_handlers()._ship_cargo_manifest_text(ship_entity_id)


func _garrison_occupant_rows(entity_id: int) -> Array[Dictionary]:
	return _menu_handlers()._garrison_occupant_rows(entity_id)


func get_ship_cargo_manifest_text(ship_entity_id: int) -> String:
	return _ship_cargo_manifest_text(ship_entity_id)


func get_ship_unload_button(ship_entity_id: int) -> Button:
	if not is_node_ready() or ship_entity_id <= 0:
		return null
	return _command_menu.get_tile_button("unload_ship:%d" % ship_entity_id)


func press_ship_unload_button(ship_entity_id: int) -> bool:
	var button: Button = get_ship_unload_button(ship_entity_id)
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func get_garrison_release_tile_id(building_entity_id: int) -> String:
	return "release_garrison:%d" % building_entity_id


func get_garrison_release_button(building_entity_id: int) -> Button:
	if not is_node_ready() or building_entity_id <= 0:
		return null
	return _command_menu.get_tile_button(get_garrison_release_tile_id(building_entity_id))


func press_garrison_release_tile(building_entity_id: int) -> bool:
	if not is_node_ready() or building_entity_id <= 0:
		return false
	var button: Button = _command_menu.get_tile_button(get_garrison_release_tile_id(building_entity_id))
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func get_garrison_occupant_summary(building_entity_id: int) -> String:
	return _menu_handlers().get_garrison_occupant_summary(building_entity_id)


func _fill_card_view(view: Dictionary) -> Dictionary:
	return _menu_views()._fill_card_view(view)


## Orders tab for a single own military unit: only the stance tiles the
## authoritative world can actually store (hidden otherwise).
func _fill_stance_tab(view: Dictionary) -> Dictionary:
	return _menu_views()._fill_stance_tab(view)


func _fill_log_view(view: Dictionary) -> Dictionary:
	return _menu_views()._fill_log_view(view)


func _fill_controls_view(view: Dictionary) -> Dictionary:
	return _menu_views()._fill_controls_view(view)


# --- Menu interaction handlers -----------------------------------------------

func _on_menu_tile_pressed(action: StringName, tile_id: String) -> void:
	return _menu_handlers()._on_menu_tile_pressed(action, tile_id)


func _on_menu_tab_selected(tab_id: StringName) -> void:
	return _menu_handlers()._on_menu_tab_selected(tab_id)


# --- Buildable roster / tile construction ------------------------------------

func _resolve_buildable_ids() -> Array[StringName]:
	return _definition_glue()._resolve_buildable_ids()


func _make_build_tile(building_id: StringName) -> Dictionary:
	return _definition_glue()._make_build_tile(building_id)


## Short block reason for a build tile, or empty when it can be placed now.
## Prefers the authoritative world gate `can_build_building`; falls back to
## age/unlock + affordability checks while the world helper is absent.
func _build_block_text(building_id: StringName, cost: Dictionary) -> String:
	return _definition_glue()._build_block_text(building_id, cost)


## Fallback prerequisite check used until the world exposes can_build_building:
## every prerequisite must be owned, alive and fully constructed.
func _fallback_missing_prerequisites(building_id: StringName) -> Array[StringName]:
	return _definition_glue()._fallback_missing_prerequisites(building_id)


func _missing_prerequisite_text(raw: Variant) -> String:
	return _definition_glue()._missing_prerequisite_text(raw)


func _building_role_summary(building_id: StringName) -> String:
	return _definition_glue()._building_role_summary(building_id)


func _building_display_name(building_id: StringName) -> String:
	return _definition_glue()._building_display_name(building_id)


func _unit_display_name(unit_id: StringName) -> String:
	return _definition_glue()._unit_display_name(unit_id)


## Reverse map from a building display name (e.g. an upgrade target name such
## as "Guard Tower") to its building id, or empty when nothing matches.
func _building_id_for_display_name(display_name: String) -> StringName:
	return _definition_glue()._building_id_for_display_name(display_name)


func _lookup_definition(method_name: StringName, content_id: StringName) -> Variant:
	return _definition_glue()._lookup_definition(method_name, content_id)


func _def_get(definition: Variant, key: String, fallback: Variant = null) -> Variant:
	return HUD_DEFINITION_RULES_SCRIPT.def_get(definition, key, fallback)


func _definition_cost(definition: Variant) -> Dictionary:
	return HUD_DEFINITION_RULES_SCRIPT.definition_cost(definition)


## Effective training cost for [param unit_id] paid by the local player.
## Nation-specific costs (for example a nation-specific Worker resource) are
## owned by the authoritative world; when the world has no get_unit_cost
## getter or returns an unusable payload, fall back to the static definition
## cost.
func _effective_unit_cost(unit_id: StringName, definition: Variant) -> Dictionary:
	return _definition_glue()._effective_unit_cost(unit_id, definition)


## Keeps only positive numeric cost entries keyed by StringName resource kind.
func _normalize_cost_entries(raw: Dictionary) -> Dictionary:
	return HUD_DEFINITION_RULES_SCRIPT.normalize_cost_entries(raw)


func _definition_text(definition: Variant, key: String) -> String:
	return HUD_DEFINITION_RULES_SCRIPT.definition_text(definition, key)


# --- Affordability / unlock / world facade helpers ---------------------------

func _owned_resource(kind: StringName) -> int:
	return HUD_DEFINITION_RULES_SCRIPT.owned_resource(
		kind, _wood_value, _stone_value, _gold_value, _food_value
	)


func _can_afford(cost: Dictionary) -> bool:
	return HUD_DEFINITION_RULES_SCRIPT.can_afford(
		cost, _wood_value, _stone_value, _gold_value, _food_value
	)


func _not_enough_text(cost: Dictionary) -> String:
	return HUD_DEFINITION_RULES_SCRIPT.not_enough_text(
		cost, _wood_value, _stone_value, _gold_value, _food_value
	)


func _unlock_block_text(item_id: StringName) -> String:
	return _definition_glue()._unlock_block_text(item_id)


func _population_capped_for(pop_cost: int) -> bool:
	return HUD_DEFINITION_RULES_SCRIPT.population_capped(_population_used, _population_cap, pop_cost)


func _bool_world_call(method_name: StringName, args: Array, fallback: bool) -> bool:
	return _definition_glue()._bool_world_call(method_name, args, fallback)


func _has_world_method(method_name: StringName) -> bool:
	return _world != null and is_instance_valid(_world) and _world.has_method(method_name)


func _world_call(method_name: StringName, args: Array = []) -> Variant:
	return _definition_glue()._world_call(method_name, args)


func _is_object_alive(candidate: Variant) -> bool:
	return _definition_glue()._is_object_alive(candidate)


# --- Minimap-side resource column & idle workers -----------------------------

func _process(delta: float) -> void:
	if not is_node_ready():
		return
	advance_under_attack_alert(delta)
	if _result_visible and _result_prompt_label != null:
		var prompt_visible: bool = not ControllerHintBar.is_gamepad_last_input()
		if _result_prompt_label.visible != prompt_visible:
			_result_prompt_label.visible = prompt_visible
	if _resource_insights.advance(delta, RESOURCE_INSIGHTS_INTERVAL):
		refresh_resource_insights()


## Binds the selection input controller so the idle-worker button can call its
## idle-selection API (duck-typed for compatibility with older controllers).
func set_input_controller(controller: Object) -> void:
	return _resource_view().set_input_controller(controller)


func set_local_player_id(player_id: int) -> void:
	return _resource_view().set_local_player_id(player_id)


func get_local_player_id() -> int:
	return _local_player_id


## Drops the rolling production-rate samples (fresh baseline on the next
## wallet update) and refreshes the idle/worker insights immediately.
func reset_resource_rates() -> void:
	return _resource_view().reset_resource_rates()


## Re-reads live idle-worker and worker-breakdown state and refreshes the
## hovered tooltip when one is open. Safe to call manually in tests.
func refresh_resource_insights() -> void:
	return _resource_view().refresh_resource_insights()


func _resource_row_control(kind: StringName) -> Control:
	return _resource_insights.row_control(kind)


func _can_show_resource_tooltips() -> bool:
	return _resource_view()._can_show_resource_tooltips()


func _clear_resource_hover() -> void:
	_resource_insights.clear_hover()


func _on_resource_row_mouse_entered(kind: StringName) -> void:
	return _resource_view()._on_resource_row_mouse_entered(kind)


func _on_resource_row_mouse_exited(kind: StringName) -> void:
	return _resource_view()._on_resource_row_mouse_exited(kind)


func _on_idle_workers_button_mouse_entered() -> void:
	return _resource_view()._on_idle_workers_button_mouse_entered()


func _on_idle_workers_button_mouse_exited() -> void:
	return _resource_view()._on_idle_workers_button_mouse_exited()


func _on_idle_workers_button_gui_input(event: InputEvent) -> void:
	return _resource_view()._on_idle_workers_button_gui_input(event)


func _on_idle_workers_button_pressed() -> void:
	return _resource_view()._on_idle_workers_button_pressed()


## Simulates/invokes the idle-worker button action. Additive (Shift+click)
## selects every idle worker; a plain press selects the next one.
func press_idle_workers_button(additive: bool = false) -> bool:
	return _resource_view().press_idle_workers_button(additive)


# --- Resource column / idle button queries -----------------------------------

func get_resource_column() -> Control:
	return _resource_column


func get_resource_row(kind: StringName) -> Control:
	return _resource_row_control(kind)


func get_idle_workers_button() -> Button:
	return _idle_workers_button


func get_idle_workers_text() -> String:
	return _idle_workers_button.text if _idle_workers_button != null else ""


func get_idle_worker_count() -> int:
	return _resource_insights.get_idle_worker_count()


func get_idle_workers_tooltip_text() -> String:
	return ResourceHudRates.IDLE_TOOLTIP_TEXT


func get_resource_tooltip() -> Control:
	return _resource_tooltip


func get_resource_tooltip_label() -> Label:
	return _resource_tooltip_label


func is_resource_tooltip_visible() -> bool:
	return _resource_tooltip != null and _resource_tooltip.visible


func get_resource_tooltip_text(kind: StringName) -> String:
	return _resource_insights.get_tooltip_text(kind)


func get_resource_rate_per_minute(kind: StringName, now_seconds: float = -1.0) -> float:
	return _resource_insights.get_rate_per_minute(kind, now_seconds)


func get_column_value_text(kind: StringName) -> String:
	if not _resource_rows.has(kind):
		return ""
	var entry: Dictionary = _resource_rows[kind] as Dictionary
	var label: Label = entry.get("value") as Label
	return label.text if label != null else ""


# --- Top-right bar: menu button + compact chat box ---------------------------

func _setup_top_bar() -> void:
	return _chat_panel_api()._setup_top_bar()


func _setup_chat_panel() -> void:
	return _chat_panel_api()._setup_chat_panel()


func _on_menu_button_pressed() -> void:
	_close_chat_log(true)
	menu_requested.emit()
	var host: Node = get_parent()
	if host != null and host.has_method("open_pause_menu"):
		host.call("open_pause_menu")


func press_menu_button() -> bool:
	if not is_node_ready() or _menu_button == null:
		return false
	_menu_button.pressed.emit()
	return true


func _on_chat_send_button_pressed() -> void:
	return _chat_panel_api()._on_chat_send_button_pressed()


func _on_chat_log_button_pressed() -> void:
	return _chat_panel_api()._on_chat_log_button_pressed()


func _on_chat_input_focus_entered() -> void:
	return _chat_panel_api()._on_chat_input_focus_entered()


## Clicking anywhere on the chat bubble/box (glyph, padding, input) focuses
## the text field instead of leaking the click to the world.
func _on_chat_box_gui_input(event: InputEvent) -> void:
	return _chat_panel_api()._on_chat_box_gui_input(event)


## Focuses the compact chat input (opening the log) when chat is available.
func focus_chat_input() -> bool:
	return _chat_panel_api().focus_chat_input()


## True while any editable text field in this HUD's viewport owns focus.
func is_text_input_focused() -> bool:
	return TextFocusGuard.has_text_focus(self)


func _on_chat_input_gui_input(event: InputEvent) -> void:
	return _chat_panel_api()._on_chat_input_gui_input(event)


func _on_chat_input_submitted(_text: String) -> void:
	return _chat_panel_api()._on_chat_input_submitted(_text)


func _submit_compact_chat() -> bool:
	return _chat_panel_api()._submit_compact_chat()


func _on_chat_message_submitted(channel: StringName, text: String) -> void:
	return _chat_panel_api()._on_chat_message_submitted(channel, text)


func _on_chat_panel_closed() -> void:
	return _chat_panel_api()._on_chat_panel_closed()


func _open_chat_log() -> void:
	return _chat_panel_api()._open_chat_log()


func _close_chat_log(release_focus: bool = false) -> void:
	return _chat_panel_api()._close_chat_log(release_focus)


func _is_chat_log_open() -> bool:
	return _chat_panel_api()._is_chat_log_open()


func _is_chat_input_editable() -> bool:
	return _chat_panel_api()._is_chat_input_editable()


func _refresh_chat_input_state() -> void:
	return _chat_panel_api()._refresh_chat_input_state()


func _refresh_chat_unread_badge() -> void:
	return _chat_panel_api()._refresh_chat_unread_badge()


## Binds a server-authoritative chat client (DedicatedRoomClient shape:
## send_chat, can_use_chat, get_chat_entries, get_unread_chat_count,
## mark_chat_read, has_team_ally, chat_changed, chat_notice). Pass null to
## return to the offline local echo used by Skirmish vs AI.
func configure_chat(chat_client: Object, local_slot: int = 1, local_team_id: int = 0, local_player_name: String = LOCAL_PLAYER_NAME) -> void:
	_chat_panel_api().configure_chat(chat_client, local_slot, local_team_id, local_player_name)
	_onboarding_hints.set_multiplayer(_is_multiplayer_hints_context())


func _sync_chat_from_client() -> void:
	return _chat_panel_api()._sync_chat_from_client()


func _on_chat_client_changed() -> void:
	return _chat_panel_api()._on_chat_client_changed()


func _on_chat_client_notice(message: String) -> void:
	return _chat_panel_api()._on_chat_client_notice(message)


# --- Top-right / chat query API ----------------------------------------------

func get_match_strip() -> Control:
	return _match_strip


func get_objective_label() -> Label:
	return _objective_label


func get_objective_text() -> String:
	return OBJECTIVE_TEXT


func get_top_right_bar() -> Control:
	return _top_right_bar


func get_menu_button() -> Button:
	return _menu_button


func get_menu_button_text() -> String:
	return MENU_BUTTON_TEXT


func get_menu_button_tooltip() -> String:
	return MENU_BUTTON_TOOLTIP


func get_chat_box() -> Control:
	return _chat_box


func get_chat_input() -> LineEdit:
	return _chat_input


func get_chat_send_button() -> Button:
	return _chat_send_button


func get_chat_log_button() -> Button:
	return _chat_log_button


func get_chat_unread_badge() -> Label:
	return _chat_unread_badge


func get_chat_panel() -> ChatPanel:
	return _chat_panel


func is_chat_log_open() -> bool:
	return _is_chat_log_open()


func is_chat_input_editable() -> bool:
	return _is_chat_input_editable()


func is_chat_input_focused() -> bool:
	return _chat_input != null and _chat_input.has_focus()


func get_chat_input_text() -> String:
	return _chat_input.text if _chat_input != null else ""


func set_chat_input_text(text: String) -> void:
	if _chat_input != null:
		_chat_input.text = text.left(ChatPolicy.MAX_MESSAGE_LENGTH)


func press_chat_send_button() -> bool:
	if not is_node_ready() or _chat_send_button == null or _chat_send_button.disabled:
		return false
	_chat_send_button.pressed.emit()
	return true


func get_chat_rendered_lines() -> Array[String]:
	return _chat_panel.get_rendered_lines() if _chat_panel != null else []


func get_chat_unread_count() -> int:
	return _chat_unread_count


# --- Full-screen inspect overlay ---------------------------------------------

## Opens the inspect page for command-menu tile [param tile_id] (build, train,
## research, age, upgrade, hero skill, recall, specialization, drill or a
## selection chip). Returns false when the tile has no inspectable target.
func open_inspect_tile(tile_id: String) -> bool:
	return _overlays().open_inspect_tile(tile_id)


## Opens the inspect page for the current selection (selection card / header).
func open_selection_inspect() -> bool:
	return _overlays().open_selection_inspect()


## Opens the inspect page for relic [param relic_id]; an optional pickup/loot
## dictionary adds its current site status to the page.
func open_relic_inspect(relic_id: StringName, pickup: Dictionary = {}) -> bool:
	return _overlays().open_relic_inspect(relic_id, pickup)


## Opens the full-screen inspect overlay on [param target]. While open the scene
## tree is paused (restored on close unless it was already paused), Help is
## closed first and Esc closes inspect before anything else.
func open_inspect(target: Dictionary) -> bool:
	return _overlays().open_inspect(target)


## Closes the inspect overlay and restores the tree pause state when the HUD
## was the one that paused it.
func close_inspect() -> void:
	return _overlays().close_inspect()


func is_inspect_open() -> bool:
	return _inspect_overlay != null and _inspect_overlay.is_open()


func get_inspect_overlay() -> InspectOverlay:
	_ensure_inspect_overlay()
	return _inspect_overlay


## Last resolved inspect target dictionary (empty before the first open).
func get_inspect_target() -> Dictionary:
	return _inspect_target.duplicate(true)


func _ensure_inspect_overlay() -> void:
	return _overlays()._ensure_inspect_overlay()


func _on_inspect_closed() -> void:
	return _overlays()._on_inspect_closed()


func _release_inspect_pause() -> void:
	return _overlays()._release_inspect_pause()


func _inspect_disabled_tile_at(point: Vector2) -> bool:
	return _overlays()._inspect_disabled_tile_at(point)


func _on_menu_tile_inspected(_action: StringName, tile_id: String) -> void:
	return _overlays()._on_menu_tile_inspected(_action, tile_id)


func _on_menu_header_inspected() -> void:
	return _overlays()._on_menu_header_inspected()


func _inspect_targets_deps() -> Dictionary:
	return _overlays()._inspect_targets_deps()


func _resolve_inspect_target_for_tile(tile_id: String) -> Dictionary:
	return _overlays()._resolve_inspect_target_for_tile(tile_id)


func _resolve_selection_inspect_target() -> Dictionary:
	return _overlays()._resolve_selection_inspect_target()


# --- Help Codex overlay -------------------------------------------------------

## Opens the Help Codex overlay above the HUD. While it is open the battle is
## paused through the scene tree (restored on close unless the tree was already
## paused), and the overlay itself consumes Esc and toggle_help to close.
func open_help(section_id: StringName = &"") -> void:
	return _overlays().open_help(section_id)


## Closes the Help Codex overlay and restores the tree pause state when the HUD
## was the one that paused it.
func close_help() -> void:
	return _overlays().close_help()


func is_help_open() -> bool:
	return _help_overlay != null and _help_overlay.is_open()


func get_help_overlay() -> HelpOverlay:
	_ensure_help_overlay()
	return _help_overlay


func _ensure_help_overlay() -> void:
	return _overlays()._ensure_help_overlay()


func _on_help_closed() -> void:
	return _overlays()._on_help_closed()


func _release_help_pause() -> void:
	return _overlays()._release_help_pause()


func _exit_tree() -> void:
	_release_help_pause()
	_release_inspect_pause()
	_onboarding_hints.kill_tween()


# --- First-match onboarding hints ---------------------------------------------

## True when the HUD is bound to a networked match: the network HUD world
## exposes get_local_team (absent on local SkirmishWorld) and/or a networked
## chat client was configured. Keeps local Skirmish on the original hints.
func _is_multiplayer_hints_context() -> bool:
	if _world != null and is_instance_valid(_world):
		if _world.has_method(&"get_local_team") and _world.has_method(&"get_active_player_ids"):
			return true
	return _chat_client != null and is_instance_valid(_chat_client)


## Shows the first-match hint card when this profile has not completed the
## sequence yet, the HUD is bound to a world and the environment is not
## headless (tests force it with [method OnboardingHints.set_force_visible]).
func maybe_show_first_match_hints() -> bool:
	return _onboarding_hints.maybe_show(
		self, _root, onboarding_hints_enabled, _world != null, _is_multiplayer_hints_context()
	)


func _maybe_start_onboarding_hints() -> void:
	maybe_show_first_match_hints()


## Advances to the next hint; advancing past the last hint completes the
## sequence and records the seen flag. Returns false when no hint is active.
func advance_onboarding_hint() -> bool:
	return _onboarding_hints.advance()


## Dismisses the whole sequence (Esc, Skip or Dismiss) and records the seen
## flag so the hints do not repeat for this profile.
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


func _sync_onboarding_hint_view() -> void:
	_onboarding_hints.sync_visible(_hud_visible, _input_blocked)
