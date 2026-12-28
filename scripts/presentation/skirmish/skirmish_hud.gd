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
var _onboarding_hint_active: bool = false
var _onboarding_hint_finished: bool = false
var _onboarding_hint_index: int = 0
var _onboarding_hint_pill: PanelContainer = null
var _onboarding_hint_kicker: Label = null
var _onboarding_hint_label: Label = null
var _onboarding_hint_dots: Label = null
var _onboarding_hint_tween: Tween = null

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
var _resource_rates: ResourceHudRates = ResourceHudRates.new()
var _local_player_id: int = 1
var _hero_skill_refresh_signature: String = ""
var _input_controller: Object = null
var _hovered_resource_kind: StringName = &""
var _hovered_idle_button: bool = false
var _idle_click_additive: bool = false
var _idle_worker_count: int = 0
var _worker_counts_cache: Dictionary = {}
var _insights_accumulator: float = 0.0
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
var _idle_button_initialized: bool = false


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
	_column_wood_icon.texture = SkirmishHudIcons.get_icon(&"resource.wood")
	_column_stone_icon.texture = SkirmishHudIcons.get_icon(&"resource.stone")
	_column_gold_icon.texture = SkirmishHudIcons.get_icon(&"resource.gold")
	_column_food_icon.texture = SkirmishHudIcons.get_icon(&"resource.food")
	_column_population_icon.texture = SkirmishHudIcons.get_icon(&"resource.population")
	_resource_rows = {
		&"wood": {"row": _resource_row_wood, "value": _column_wood_value},
		&"stone": {"row": _resource_row_stone, "value": _column_stone_value},
		&"gold": {"row": _resource_row_gold, "value": _column_gold_value},
		&"food": {"row": _resource_row_food, "value": _column_food_value},
	}
	for kind: StringName in ResourceHudRates.RESOURCE_ORDER:
		var entry: Dictionary = _resource_rows[kind] as Dictionary
		var row: Control = entry["row"] as Control
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = Control.CURSOR_HELP
		row.mouse_entered.connect(_on_resource_row_mouse_entered.bind(kind))
		row.mouse_exited.connect(_on_resource_row_mouse_exited.bind(kind))
	_idle_workers_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_idle_workers_button.pressed.connect(_on_idle_workers_button_pressed)
	_idle_workers_button.gui_input.connect(_on_idle_workers_button_gui_input)
	_idle_workers_button.mouse_entered.connect(_on_idle_workers_button_mouse_entered)
	_idle_workers_button.mouse_exited.connect(_on_idle_workers_button_mouse_exited)
	_resource_tooltip.visible = false
	_resource_tooltip_label.text = ""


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
	if not text_focused and not _result_visible and _onboarding_hint_active:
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
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return false
		var code: int = key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode
		return code == KEY_ENTER or code == KEY_KP_ENTER
	if event is InputEventAction:
		var action_event: InputEventAction = event as InputEventAction
		return action_event.pressed and (action_event.action == &"ui_accept" or action_event.action == &"ui_confirm")
	return false


func _is_event_over_visible_card(mouse_event: InputEventMouseButton) -> bool:
	if _is_point_over_visible_card(mouse_event.position):
		return true
	var viewport: Viewport = get_viewport()
	if viewport == null or viewport.get_visible_rect().has_point(mouse_event.position):
		return false
	var canvas_position: Vector2 = viewport.get_final_transform() * mouse_event.position
	return _is_point_over_visible_card(canvas_position)


func _is_event_over_gui_control(mouse_event: InputEventMouseButton) -> bool:
	if _classify_gui_target_at(_root, mouse_event.position) == 1:
		return true
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return false
	var canvas_position: Vector2 = viewport.get_final_transform() * mouse_event.position
	if canvas_position.is_equal_approx(mouse_event.position):
		return false
	return _classify_gui_target_at(_root, canvas_position) == 1


func _classify_gui_target_at(control: Control, point: Vector2) -> int:
	if control == null or not is_instance_valid(control) or not control.is_visible_in_tree():
		return 0
	if not control.get_global_rect().has_point(point):
		return 0
	for child: Node in control.get_children():
		if child is Control:
			var child_kind: int = _classify_gui_target_at(child as Control, point)
			if child_kind != 0:
				return child_kind
	if control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return 0
	if control is BaseButton and (control as BaseButton).disabled:
		return 2
	if control.mouse_filter == Control.MOUSE_FILTER_STOP:
		return 1
	return 0


func _is_point_over_visible_card(point: Vector2) -> bool:
	if not _hud_visible:
		return false
	for card: Control in [
		_match_strip, _top_right_bar, _command_menu, _minimap, _feedback_toast,
		_result_overlay, _resource_column, _idle_workers_button, _territory_panel,
		_order_queue_strip, _production_queue_strip,
	]:
		if card != null and card.is_visible_in_tree() and card.get_global_rect().has_point(point):
			return true
	if _chat_panel != null and _chat_panel.is_open():
		var panel_rect: Rect2 = _chat_panel.get_panel_rect()
		if panel_rect.has_area() and panel_rect.has_point(point):
			return true
	return false


func _is_point_over_minimap(point: Vector2) -> bool:
	return _minimap != null and _minimap.is_visible_in_tree() and _minimap.get_global_rect().has_point(point)


func _is_point_over_chat_ui(point: Vector2) -> bool:
	if _is_point_over_chat_ui_canvas(point):
		return true
	var viewport: Viewport = get_viewport()
	if viewport == null or viewport.get_visible_rect().has_point(point):
		return false
	return _is_point_over_chat_ui_canvas(viewport.get_final_transform() * point)


func _is_point_over_chat_ui_canvas(point: Vector2) -> bool:
	if _chat_box != null and _chat_box.is_visible_in_tree() and _chat_box.get_global_rect().has_point(point):
		return true
	if _chat_panel != null and _chat_panel.is_open():
		var panel_rect: Rect2 = _chat_panel.get_panel_rect()
		if panel_rect.has_area() and panel_rect.has_point(point):
			return true
	return false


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
	var next_wood: int = maxi(wood, 0)
	var next_stone: int = maxi(stone, 0)
	var next_gold: int = maxi(gold, 0)
	var next_food: int = maxi(food, 0) if food >= 0 else _food_value
	if next_wood == _wood_value and next_stone == _stone_value and next_gold == _gold_value and next_food == _food_value:
		return
	_wood_value = next_wood
	_stone_value = next_stone
	_gold_value = next_gold
	_food_value = next_food
	_resource_text = SkirmishHudFormat.format_resources(_wood_value, _stone_value, _gold_value, food)
	var wallet: Dictionary = {
		&"wood": _wood_value, &"stone": _stone_value, &"gold": _gold_value,
	}
	if food >= 0:
		wallet[&"food"] = _food_value
	_resource_rates.sample_wallet(_now_seconds(), wallet)
	_apply_resource_view()
	_on_menu_dirty()


func update_food(food: int) -> void:
	var next_food: int = maxi(food, 0)
	if next_food == _food_value:
		return
	_food_value = next_food
	_resource_text = SkirmishHudFormat.format_resources(_wood_value, _stone_value, _gold_value, _food_value)
	_resource_rates.sample_resource(_now_seconds(), &"food", _food_value)
	_apply_resource_view()
	_on_menu_dirty()


func get_food_value() -> int:
	return _food_value


func update_population(used: int, cap: int) -> void:
	_population_used = maxi(used, 0)
	_population_cap = maxi(cap, 0)
	_population_text = SkirmishHudFormat.format_population(_population_used, _population_cap)
	_apply_population_view()
	# Always refresh the menu: this is also the lightweight HUD refresh hook
	# used after world-side unlock/prerequisite changes (tests + match sync).
	_on_menu_dirty()


func _apply_resource_view() -> void:
	for kind: StringName in ResourceHudRates.RESOURCE_ORDER:
		if not _resource_rows.has(kind):
			continue
		var entry: Dictionary = _resource_rows[kind] as Dictionary
		var value_label: Label = entry.get("value") as Label
		if value_label != null:
			var text: String = str(_resource_value_for(kind))
			if value_label.text != text:
				value_label.text = text


func _resource_value_for(kind: StringName) -> int:
	match kind:
		&"wood":
			return _wood_value
		&"stone":
			return _stone_value
		&"gold":
			return _gold_value
		&"food":
			return _food_value
		_:
			return 0


func _apply_population_view() -> void:
	if _column_population_value != null:
		var text: String = "%d / %d" % [_population_used, _population_cap]
		if _column_population_value.text != text:
			_column_population_value.text = text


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
	if _result_overlay == null:
		return
	if _result_visible:
		_clear_resource_hover()
		_close_chat_log(true)
	_refresh_chat_input_state()
	_result_overlay.visible = _hud_visible and _result_visible
	if _result_details != null:
		if _result_visible and _result_rich and not _result_view.is_empty():
			_result_details.apply_view(_result_view)
		_result_details.visible = _result_visible and _result_rich
	_result_title_label.text = _result_title
	_result_message_label.text = _result_message
	_result_prompt_label.text = _result_prompt_text
	_refresh_result_prompt_visibility()
	var outcome: StringName = &"draw"
	var upper: String = _result_title.to_upper()
	if upper.contains("VICTORY") or upper.contains("WIN"):
		outcome = &"win"
	elif upper.contains("DEFEAT") or upper.contains("LOSS"):
		outcome = &"loss"
	var color: Color = AccessibilityPalette.result_color(outcome)
	_result_title_label.add_theme_color_override("font_color", color)
	_apply_result_cue(
		AccessibilityPalette.result_glyph(outcome) if _result_visible and not _result_title.is_empty() else "",
		color
	)


## Hides the HUD's keyboard-only result prompt while a gamepad was the last
## input device (MatchResultPanel already hides its own prompt + shows the
## controller hint bar); avoids showing both keyboard and gamepad prompts.
func _refresh_result_prompt_visibility() -> void:
	if _result_prompt_label == null:
		return
	_result_prompt_label.visible = not ControllerHintBar.is_gamepad_last_input()


## Non-color cue glyph shown above the result title when a colorblind palette
## is active (empty and hidden when colorblind_mode is off).
func _apply_result_cue(glyph: String, color: Color) -> void:
	if _result_cue_label == null and not glyph.is_empty():
		var parent: Node = _result_title_label.get_parent()
		if parent != null:
			_result_cue_label = Label.new()
			_result_cue_label.name = "ResultCueLabel"
			_result_cue_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_result_cue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			parent.add_child(_result_cue_label)
			parent.move_child(_result_cue_label, 0)
	if _result_cue_label == null:
		return
	_result_cue_label.text = glyph
	_result_cue_label.visible = not glyph.is_empty()
	WarsOfZurnaTheme.apply_scaled_font(_result_cue_label, 24)
	_result_cue_label.add_theme_color_override("font_color", color)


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
	_selection_present = true
	_selection_title = title if not title.strip_edges().is_empty() else NO_SELECTION_TITLE
	_selection_health = health_text
	_selection_status = status_text
	_selection_ctx = {}
	var next_key: String = "legacy:%s:%s" % [_selection_title, health_text]
	if next_key != _menu_context_key:
		_menu_context_key = next_key
		_active_tab = &""
	_on_menu_dirty()


func clear_selection_summary() -> void:
	_selection_present = false
	_selection_ctx = {}
	_selection_title = NO_SELECTION_TITLE
	_selection_health = ""
	_selection_status = NO_SELECTION_STATUS
	_on_menu_dirty()


## Rich selection snapshot from SkirmishMatch. Keys (all optional):
## `empty`, `kind`, `owner`, `context_key`, `icon_key`, `kicker`, `title`,
## `hp_current`, `hp_max`, `health_text`, `status`, `status_tooltip`,
## `has_own_worker`, `building_id`, `building_entity_id`, `constructed`,
## `build_progress`, `show_focus`, `chips` (Array of {icon_key, unit_id, label}).
func set_selection_context(context: Dictionary) -> void:
	var next_context: Dictionary = context.duplicate(true)
	if next_context == _selection_ctx:
		return
	_selection_ctx = next_context
	_selection_present = not bool(_selection_ctx.get("empty", false))
	if not _selection_present:
		_selection_ctx = {}
		_selection_title = NO_SELECTION_TITLE
		_selection_health = ""
		_selection_status = NO_SELECTION_STATUS
		_selection_chips = []
		_selection_overflow = 0
	else:
		_selection_title = str(_selection_ctx.get("title", _selection_title))
		_selection_health = str(_selection_ctx.get("health_text", _selection_health))
		_selection_status = str(_selection_ctx.get("status", _selection_status))
		var raw_chips: Variant = _selection_ctx.get("chips", null)
		if raw_chips is Array:
			_selection_chips = (raw_chips as Array).duplicate()
			_selection_overflow = int(_selection_ctx.get("chips_overflow", 0))
	var next_key: String = str(_selection_ctx.get("context_key", "" if _selection_present else "empty"))
	if next_key != _menu_context_key:
		_menu_context_key = next_key
		_active_tab = &""
		if _combat_log_open:
			_combat_log_open = false
			combat_log_toggled.emit(false)
	_on_menu_dirty()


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
	var next_chips: Array = chips.duplicate(true)
	var next_overflow: int = maxi(overflow, 0)
	if next_chips == _selection_chips and next_overflow == _selection_overflow:
		return
	_selection_chips = next_chips
	_selection_overflow = next_overflow
	_on_menu_dirty()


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
	var cleaned_name: String = target_name.strip_edges()
	if building_entity_id <= 0 or cleaned_name.is_empty() or not _selection_present:
		hide_upgrade_option()
		return
	var resolved_target_id: StringName = target_id
	if resolved_target_id == &"":
		resolved_target_id = _building_id_for_display_name(cleaned_name)
	var resolved_time: float = time_seconds
	if resolved_time < 0.0:
		resolved_time = _upgrade_time_from_world(building_entity_id)
	var cleaned_reason: String = reason_text.strip_edges()
	var entry: Dictionary = {
		"option_id": resolved_target_id if resolved_target_id != &"" else cleaned_name,
		"target_id": resolved_target_id,
		"name": cleaned_name,
		"cost": cost.duplicate(true),
		"time": maxf(resolved_time, 0.0),
		"available": cleaned_reason.is_empty(),
		"reason": &"",
		"reason_text": cleaned_reason,
		"legacy": true,
	}
	_apply_upgrade_state(building_entity_id, [entry], upgrading, progress, resolved_target_id)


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
	if building_entity_id <= 0 or not _selection_present:
		hide_upgrade_option()
		return
	var entries: Array[Dictionary] = []
	for raw: Variant in options:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = _normalize_upgrade_option(raw as Dictionary)
		if not entry.is_empty():
			entries.append(entry)
	if entries.is_empty():
		hide_upgrade_option()
		return
	_apply_upgrade_state(building_entity_id, entries, upgrading, progress, active_target_id)


func hide_upgrade_option() -> void:
	var changed: bool = (
		_upgrade_visible or _upgrade_entity_id != 0
		or not _upgrade_options.is_empty() or not _upgrade_tile_options.is_empty()
	)
	_upgrade_visible = false
	_upgrade_entity_id = 0
	_upgrade_options.clear()
	_upgrade_tile_options.clear()
	_upgrade_active_target_id = &""
	if changed:
		_on_menu_dirty()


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
	var target_id: StringName = StringName(str(raw.get("target_id", &"")))
	var option_id: StringName = StringName(str(raw.get("option_id", &"")))
	var target_name: String = str(raw.get("name", raw.get("display_name", ""))).strip_edges()
	if target_name.is_empty() and target_id != &"":
		target_name = _building_display_name(target_id)
	if target_name.is_empty():
		return {}
	var raw_cost: Variant = raw.get("cost", {})
	var cost: Dictionary = (raw_cost as Dictionary) if raw_cost is Dictionary else {}
	var raw_time: Variant = raw.get("time", raw.get("time_seconds", 0.0))
	var time_seconds: float = 0.0
	if raw_time is float or raw_time is int:
		time_seconds = maxf(float(raw_time), 0.0)
	var raw_reason: Variant = raw.get("reason", &"")
	var reason_code: StringName = StringName(str(raw_reason)) if raw_reason != null else &""
	if reason_code == &"ok":
		reason_code = &""
	return {
		"option_id": option_id if option_id != &"" else target_id,
		"target_id": target_id,
		"name": target_name,
		"cost": cost.duplicate(true),
		"time": time_seconds,
		"available": bool(raw.get("available", true)),
		"reason": reason_code,
		"reason_text": str(raw.get("reason_text", "")).strip_edges(),
		"legacy": false,
	}


func _apply_upgrade_state(
	building_entity_id: int,
	entries: Array[Dictionary],
	upgrading: bool,
	progress: float,
	active_target_id: StringName
) -> void:
	var next_progress: float = clampf(progress, 0.0, 1.0)
	if (
		_upgrade_visible and _upgrade_entity_id == building_entity_id
		and _upgrade_upgrading == upgrading
		and is_equal_approx(_upgrade_progress, next_progress)
		and _upgrade_active_target_id == active_target_id
		and _upgrade_options == entries
	):
		return
	_upgrade_visible = true
	_upgrade_entity_id = building_entity_id
	_upgrade_options = entries.duplicate(true)
	_upgrade_upgrading = upgrading
	_upgrade_progress = next_progress
	_upgrade_active_target_id = active_target_id
	var primary: Dictionary = _upgrade_options[0]
	_upgrade_target_name = str(primary.get("name", "Upgrade"))
	_upgrade_cost = (primary.get("cost", {}) as Dictionary).duplicate(true)
	var primary_reason: String = str(primary.get("reason_text", "")).strip_edges()
	if primary_reason.is_empty() and not bool(primary.get("available", true)):
		primary_reason = _upgrade_reason_text(
			primary.get("reason", &"") as StringName, ""
		).trim_suffix(".")
	_upgrade_reason = primary_reason
	if upgrading:
		_upgrade_text = "Upgrading → %s  %d%%" % [
			_upgrade_target_name, int(round(_upgrade_progress * 100.0)),
		]
		_upgrade_tooltip = "Upgrade to %s in progress." % _upgrade_target_name
	else:
		_upgrade_text = "Upgrade → %s (%s)" % [
			_upgrade_target_name, SkirmishHudFormat.format_compact_cost(_upgrade_cost),
		]
		_upgrade_tooltip = "Upgrade to %s — %s" % [
			_upgrade_target_name, SkirmishHudFormat.format_cost(_upgrade_cost),
		]
		if not _upgrade_reason.is_empty():
			_upgrade_tooltip = "%s  ·  %s" % [_upgrade_tooltip, _upgrade_reason]
	_on_menu_dirty()


func _upgrade_time_from_world(building_entity_id: int) -> float:
	var raw_time: Variant = _world_call(&"get_upgrade_time", [building_entity_id])
	if raw_time is float or raw_time is int:
		return maxf(float(raw_time), 0.0)
	return 0.0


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
	_feedback_sequence += 1
	_feedback_text = message
	_feedback_is_error = is_error
	_apply_feedback_view()
	if not message.is_empty():
		_schedule_feedback_clear(_feedback_sequence)


func _apply_feedback_view() -> void:
	if _feedback_toast == null:
		return
	_feedback_toast.visible = not _feedback_text.is_empty()
	var cue_glyph: String = AccessibilityPalette.toast_glyph(_feedback_is_error)
	_feedback_label.text = (
		_feedback_text if cue_glyph.is_empty() or _feedback_text.is_empty()
		else "%s  %s" % [cue_glyph, _feedback_text]
	)
	var toast_color: Color = TOAST_ERROR_TEXT if _feedback_is_error else TOAST_NORMAL_TEXT
	if AccessibilityPalette.cues_enabled():
		toast_color = AccessibilityPalette.toast_color(_feedback_is_error)
	_feedback_label.add_theme_color_override("font_color", toast_color)
	var style: StyleBox = _toast_error_style if _feedback_is_error else _toast_normal_style
	if style != null:
		_feedback_toast.add_theme_stylebox_override("panel", style)


func get_feedback_text() -> String:
	return _feedback_text


func is_feedback_error() -> bool:
	return _feedback_is_error


func is_feedback_visible() -> bool:
	return _feedback_toast != null and _feedback_toast.visible


func _schedule_feedback_clear(sequence: int) -> void:
	if not is_inside_tree():
		return
	var duration: float = get_effective_toast_duration_seconds()
	if GameSettings.is_reduced_motion():
		duration = minf(duration, REDUCED_MOTION_TOAST_SECONDS)
	var timer: SceneTreeTimer = get_tree().create_timer(duration)
	timer.timeout.connect(_on_feedback_timeout.bind(sequence))


func _on_feedback_timeout(sequence: int) -> void:
	if sequence != _feedback_sequence:
		return
	if _feedback_is_error:
		return
	_feedback_text = ""
	_apply_feedback_view()


# --- Command layer: queue strip + under-attack alert ------------------------

func _setup_command_layer_widgets() -> void:
	_order_queue_strip = OrderQueueStrip.new()
	_order_queue_strip.name = "OrderQueueStrip"
	_order_queue_strip.visible = false
	_order_queue_strip.anchor_left = 0.0
	_order_queue_strip.anchor_right = 0.0
	_order_queue_strip.anchor_top = 1.0
	_order_queue_strip.anchor_bottom = 1.0
	_root.add_child(_order_queue_strip)
	_order_queue_strip.cancel_index_requested.connect(func(index: int) -> void: queue_cancel_index_requested.emit(index))
	_order_queue_strip.cancel_last_requested.connect(func() -> void: queue_cancel_last_requested.emit())
	_order_queue_strip.clear_requested.connect(func() -> void: queue_clear_requested.emit())
	_production_queue_strip = ProductionQueueStrip.new()
	_production_queue_strip.name = "ProductionQueueStrip"
	_production_queue_strip.visible = false
	_production_queue_strip.anchor_left = 0.0
	_production_queue_strip.anchor_right = 0.0
	_production_queue_strip.anchor_top = 1.0
	_production_queue_strip.anchor_bottom = 1.0
	_root.add_child(_production_queue_strip)
	_production_queue_strip.cancel_index_requested.connect(_on_production_queue_chip_cancel)
	_under_attack_toast = PanelContainer.new()
	_under_attack_toast.name = "UnderAttackToast"
	_under_attack_toast.visible = false
	_under_attack_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_under_attack_toast.custom_minimum_size = Vector2(360.0, 34.0)
	_under_attack_toast.anchor_left = 0.5
	_under_attack_toast.anchor_right = 0.5
	_under_attack_toast.offset_left = -180.0
	_under_attack_toast.offset_right = 180.0
	_under_attack_toast.offset_top = 158.0
	_under_attack_toast.offset_bottom = 192.0
	_under_attack_toast.add_theme_stylebox_override("panel", _toast_error_style)
	_root.add_child(_under_attack_toast)
	_under_attack_label = Label.new()
	_under_attack_label.name = "UnderAttackLabel"
	_under_attack_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_under_attack_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_under_attack_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	WarsOfZurnaTheme.apply_scaled_font(_under_attack_label, 14)
	_under_attack_label.add_theme_color_override("font_color", TOAST_ERROR_TEXT)
	_under_attack_toast.add_child(_under_attack_label)


## Replaces the selected unit's pending order strip (empty entries hide it).
func set_order_queue_entries(entries: Array, unit_label: String = "") -> void:
	if _order_queue_strip == null:
		return
	var signature: String = "%s|%s" % [str(entries), unit_label]
	if signature == _order_queue_signature:
		return
	_order_queue_signature = signature
	_order_queue_strip.set_entries(entries, unit_label)
	_apply_bottom_band_layout()


func get_order_queue_strip() -> OrderQueueStrip:
	return _order_queue_strip


func get_production_queue_strip() -> ProductionQueueStrip:
	return _production_queue_strip


func _on_production_queue_chip_cancel(index: int) -> void:
	if _production_queue_building_id <= 0:
		return
	cancel_production_requested.emit(_production_queue_building_id, index)


## Highlights the active formation tile in the Orders tab.
func set_current_formation(formation: StringName) -> void:
	var normalized: StringName = FormationRules.normalize(formation) if FormationRules.is_valid(formation) else &""
	if normalized == _current_formation:
		return
	_current_formation = normalized
	_on_menu_dirty()


func get_current_formation() -> StringName:
	return _current_formation


## Live cycle hotkey label for stance tiles ("" when unbound/unavailable).
func get_stance_cycle_key() -> String:
	return HelpContentBuilder.get_action_keys_text(&"cycle_stance", "")


## Stance selection snapshot supplied by SkirmishMatch in the selection context:
## `{supported, stance, mixed}`. Unsupported worlds expose no stance tiles.
func _stance_context() -> Dictionary:
	var stance: StringName = &""
	var raw: Variant = _selection_ctx.get("unit_stance", &"")
	if raw is StringName or raw is String:
		stance = StringName(str(raw))
	if not CombatStance.is_valid(stance):
		stance = &""
	return {
		"supported": bool(_selection_ctx.get("stance_supported", false)),
		"stance": stance,
		"mixed": bool(_selection_ctx.get("stance_mixed", false)),
	}


## Shows the transient under-attack toast for an aggregated world alert.
func show_under_attack_alert(position: Vector3, severity: StringName = &"unit", entity_name: String = "") -> void:
	_under_attack_position = position
	_under_attack_severity = severity
	var target: String = entity_name.strip_edges()
	if target.is_empty():
		target = "your building" if severity == &"building" else "your units"
	_under_attack_text = "Under attack — %s!" % target
	_under_attack_remaining = (
		UNDER_ATTACK_REDUCED_SECONDS if GameSettings.is_reduced_motion() else UNDER_ATTACK_TOAST_SECONDS
	)
	_apply_under_attack_view()


## Decrements the alert timer (called from _process and tests).
func advance_under_attack_alert(delta: float) -> void:
	if _under_attack_remaining <= 0.0:
		return
	_under_attack_remaining = maxf(_under_attack_remaining - maxf(delta, 0.0), 0.0)
	if _under_attack_remaining <= 0.0:
		_under_attack_text = ""
		_apply_under_attack_view()


func _apply_under_attack_view() -> void:
	if _under_attack_toast == null:
		return
	var showing: bool = _under_attack_remaining > 0.0 and not _under_attack_text.is_empty()
	_under_attack_toast.visible = showing
	if showing:
		var cue: String = AccessibilityPalette.toast_glyph(true)
		_under_attack_label.text = _under_attack_text if cue.is_empty() else "%s  %s" % [cue, _under_attack_text]
		_under_attack_toast.modulate.a = clampf(_under_attack_remaining / 0.6, 0.0, 1.0)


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
	_result_visible = true
	_result_rich = false
	_result_view = {}
	_result_title = title
	_result_message = message
	_result_prompt_text = SkirmishHudFormat.RESULT_PROMPT_TEXT
	if is_node_ready():
		_result_details.clear()
		_apply_result_view()


## Rich match result built from the authoritative snapshot via MatchResultModel.
func show_match_result(snapshot: Dictionary) -> void:
	var view: Dictionary = MatchResultModel.build_view(snapshot)
	_result_visible = true
	_result_rich = true
	_result_view = view.duplicate(true)
	_result_title = str(view.get("title", "DRAW"))
	_result_message = str(view.get("message", ""))
	_result_prompt_text = str(view.get("prompt_text", MatchResultModel.RESULT_PROMPT_TEXT))
	if is_node_ready():
		_apply_result_view()


func hide_result() -> void:
	_result_visible = false
	_result_rich = false
	_result_view = {}
	if is_node_ready():
		_result_details.clear()
		_apply_result_view()


func is_result_visible() -> bool:
	return _result_visible


func is_result_rich() -> bool:
	return _result_visible and _result_rich


func get_result_details_panel() -> MatchResultPanel:
	return _result_details if is_node_ready() else null


func get_result_view() -> Dictionary:
	return _result_view.duplicate(true)


func get_result_reason_text() -> String:
	if _result_details != null and _result_rich:
		return _result_details.get_reason_text()
	return str(_result_view.get("reason_text", ""))


func get_result_stats() -> Array[Dictionary]:
	if _result_details != null and _result_rich and _result_details.is_node_ready():
		return _result_details.get_stat_rows()
	var rows: Array[Dictionary] = []
	var raw: Variant = _result_view.get("stats", [])
	if raw is Array:
		for row: Variant in raw as Array:
			if row is Dictionary:
				rows.append((row as Dictionary).duplicate(true))
	return rows


func are_result_buttons_visible() -> bool:
	if not is_node_ready() or not _result_visible or not _result_rich:
		return false
	var button: Button = _result_details.get_rematch_button()
	return _result_details.visible and button != null and button.is_visible_in_tree()


func get_result_rematch_button() -> Button:
	return _result_details.get_rematch_button() if is_node_ready() else null


func get_result_return_button() -> Button:
	return _result_details.get_return_button() if is_node_ready() else null


## Emits [signal result_rematch_requested] if the Rematch button is clickable.
func press_result_rematch() -> bool:
	var button: Button = get_result_rematch_button()
	if button == null or not _result_rich or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


## Emits [signal result_menu_requested] if Return to Menu is clickable.
func press_result_return_to_menu() -> bool:
	var button: Button = get_result_return_button()
	if button == null or not _result_rich or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


func _on_result_rematch_pressed() -> void:
	result_rematch_requested.emit()


func _on_result_menu_pressed() -> void:
	result_menu_requested.emit()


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
	if is_node_ready() and _territory_panel != null:
		_territory_panel.set_expanded(expanded)
		_apply_territory_panel_layout()


func get_territory_toggle_button() -> Button:
	return _territory_panel.get_toggle_button() if is_node_ready() and _territory_panel != null else null


func _on_territory_expanded_changed(_expanded: bool) -> void:
	_apply_territory_panel_layout()


func _apply_territory_panel_layout() -> void:
	if not is_node_ready() or _territory_panel == null:
		return
	var expanded: bool = _territory_panel.is_expanded()
	var desired_width: float = 304.0 if expanded else 286.0
	var min_size: Vector2 = _territory_panel.get_combined_minimum_size()
	if expanded and min_size.x > desired_width:
		desired_width = min_size.x
	var desired_height: float = maxf(min_size.y, 34.0 if not expanded else 60.0)
	_territory_panel.offset_left = 20.0
	_territory_panel.offset_top = 16.0
	_territory_panel.offset_right = 20.0 + desired_width
	_territory_panel.offset_bottom = 16.0 + desired_height


func get_territory_view() -> Dictionary:
	return _territory_panel.get_view() if is_node_ready() else {}


## Re-reads territory state immediately (called on world territory signals).
func refresh_territory_hud() -> void:
	if is_node_ready() and _territory_panel != null:
		_territory_panel.refresh()
		_apply_territory_panel_layout()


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
	if not is_node_ready() or not is_instance_valid(_command_menu):
		return
	if _menu_batch_depth > 0:
		_menu_batch_dirty = true
		return
	var context: StringName = _resolve_context()
	var signature: String = _menu_input_signature(context)
	if _menu_has_applied and signature == _menu_applied_signature:
		return
	var view: Dictionary = _build_menu_view(context)
	_menu_has_applied = true
	_menu_applied_signature = signature
	_command_menu.visible = bool(view.get("visible", false))
	_command_menu.set_view(view)


## Cheap fingerprint of the HUD-side state that feeds the command menu view.
func _menu_state_signature() -> String:
	var stance_supported: bool = bool(_selection_ctx.get("stance_supported", false))
	var parts: Array[String] = [
		"sel=%s|%s|%s|%s" % [
			str(_selection_present), _selection_title, _selection_health, _selection_status,
		],
		"ctx=%s" % str(_selection_ctx),
		"chips=%s|%d" % [str(_selection_chips), _selection_overflow],
		"toggles=%s|%s|%s|%s|%s|%s|%s" % [
			str(_controls_visible), str(_combat_log_open), String(_active_tab),
			String(_build_mode_id), str(_build_menu_available), str(_hud_visible),
			String(_current_formation),
		],
		"stance=%s|%s" % [
			get_stance_cycle_key() if stance_supported else "",
			"%s:%s" % [AccessibilityPalette.team_glyph(1), str(AccessibilityPalette.team_color(1))],
		],
		"hints=%s~%s" % [_build_hint_text, _context_hint_text],
		"wallet=%d,%d,%d,%d|pop=%d,%d" % [
			_wood_value, _stone_value, _gold_value, _food_value, _population_used, _population_cap,
		],
		"train=%s|%s|%s|%.4f|%s" % [
			_train_building_signature(), str(_train_ids), str(_train_queue),
			_train_progress, _train_queue_text,
		],
		"worker=%s|%s" % [str(_spec_options), str(_drill_options)],
		"age=%s|%s|%s|%s|%s|%s|%.4f|%.2f|%s|%s|%s|%s" % [
			String(_current_age_id), _current_age_name, String(_next_age_id), _next_age_name,
			str(_age_advancing), str(_age_can_advance), _age_progress, _age_remaining,
			_age_cost_text, str(_age_cost), _age_block_text, str(_age_advance_visible),
		],
		"research=%s|%s|%.4f|%.2f|%s" % [
			String(_research_active_id), _research_active_name, _research_active_progress,
			_research_active_remaining, str(_research_entries),
		],
		"upgrade=%s|%d|%s|%s|%.4f|%s|%s|%s|%s|%s" % [
			str(_upgrade_visible), _upgrade_entity_id, str(_upgrade_options),
			str(_upgrade_upgrading), _upgrade_progress, String(_upgrade_active_target_id),
			_upgrade_target_name, str(_upgrade_cost), _upgrade_reason, _upgrade_tooltip,
		],
		"log=%s|%s" % [str(_combat_log_entry_texts), str(_combat_log_entry_categories)],
		"local=%d" % _local_player_id,
	]
	return "\n".join(parts)


func _train_building_signature() -> String:
	if _train_building == null:
		return "none"
	if not (_train_building is Object) or not is_instance_valid(_train_building as Object):
		return "freed"
	var building_object: Object = _train_building as Object
	var definition: Variant = building_object.call("get_definition") if building_object.has_method("get_definition") else null
	return "v:%d:%s:%s:%s" % [
		building_object.get_instance_id(),
		str(_def_get(definition, "building_id", "")),
		str(_def_get(definition, "display_name", "")),
		str(_is_object_alive(_train_building)),
	]


func _hero_skills_probe_signature(entries: Array[Dictionary], mounted: bool) -> String:
	var parts: Array[String] = []
	for entry: Dictionary in entries:
		var keys: Array[String] = []
		var values: Dictionary = {}
		for raw_key: Variant in entry.keys():
			var key: String = str(raw_key)
			keys.append(key)
			values[key] = entry[raw_key]
		keys.sort()
		var fields: Array[String] = []
		for key: String in keys:
			var value: Variant = values[key]
			if key == "cooldown_remaining":
				fields.append("%s=%d" % [key, int(ceilf(maxf(float(value), 0.0)))])
			else:
				fields.append("%s=%s" % [key, str(value)])
		parts.append(",".join(fields))
	parts.append("mounted:1" if mounted else "mounted:0")
	return ";".join(parts)


## World-side reads that affect command-menu tiles but do not flow through a
## HUD setter (unlock gates, prerequisites, dynamic costs, cancel previews).
func _menu_world_probe(context: StringName) -> String:
	if _world == null or not is_instance_valid(_world):
		return "world=0"
	var parts: Array[String] = []
	match context:
		&"worker":
			var ids: Array[StringName] = _resolve_buildable_ids()
			parts.append("ids=%s" % str(ids))
			for building_id: StringName in ids:
				var unlocked: bool = _bool_world_call(&"is_building_unlocked", [1, building_id], true)
				var gate: Variant = _world_call(&"can_build_building", [1, building_id, true])
				parts.append("%s:%s:%s:%s" % [
					String(building_id), str(unlocked), str(gate), _building_role_summary(building_id),
				])
				var gate_reason: String = str((gate as Dictionary).get("reason", &"")) if gate is Dictionary else ""
				if not unlocked or gate_reason == "age_locked" or gate_reason == "nation_locked":
					parts.append(str(_world_call(&"get_unlocking_age_definition", [building_id])))
			if not _has_world_method(&"can_build_building"):
				parts.append("fallback=%s" % _world_owned_buildings_digest([1]))
			for option: Dictionary in _drill_options:
				var unit_id: StringName = StringName(str(option.get("unit_id", &"")))
				if unit_id == &"":
					continue
				var unit_unlocked: bool = _bool_world_call(&"is_unit_unlocked", [1, unit_id], true)
				parts.append("d:%s:%s" % [String(unit_id), str(unit_unlocked)])
				if not unit_unlocked:
					parts.append(str(_world_call(&"get_unlocking_age_definition", [unit_id])))
			if (
				_has_world_method(&"get_repair_info") and _has_world_method(&"get_buildings")
				and bool(_selection_ctx.get("has_own_worker", false))
			):
				var buildings_raw: Variant = _world_call(&"get_buildings", [_local_player_id])
				if buildings_raw is Array:
					for raw_building: Variant in buildings_raw as Array:
						if raw_building == null or not (raw_building is Object):
							continue
						var building_object: Object = raw_building as Object
						if not is_instance_valid(building_object):
							continue
						if building_object.has_method("is_constructed") and not bool(building_object.call("is_constructed")):
							continue
						if int(building_object.get("owner_player_id")) != _local_player_id:
							continue
						var repair_entity_id: int = int(building_object.get("entity_id"))
						parts.append("r%d:%s" % [
							repair_entity_id,
							str(_world_call(&"get_repair_info", [repair_entity_id, _local_player_id])),
						])
			if _build_mode_id != &"":
				parts.append("bm=%s|%s" % [
					_building_display_name(_build_mode_id), str(get_building_cost(_build_mode_id)),
				])
		&"building":
			var info: Dictionary = _selected_building_info()
			var building_id: StringName = StringName(str(info.get("building_id", &"")))
			var entity_id: int = int(info.get("entity_id", 0))
			parts.append("info=%s" % str(info))
			parts.append("tabs=%s" % str(_building_tabs(info)))
			parts.append("techs=%s" % str(_host_building_tech_ids(building_id)))
			if building_id == &"building.town_center" and _hero_recall_supported():
				parts.append("recall=%s" % str(_hero_recall_snapshot()))
			if GarrisonCatalog.is_host(building_id) and entity_id > 0:
				parts.append("garrison=%s|%s|%s" % [
					str(_garrison_state_for_host(entity_id, building_id)),
					str(_garrison_occupant_rows(entity_id)),
					KeyBindingService.get_primary_key_label(&"garrison_alarm"),
				])
			for unit_id: StringName in _train_ids:
				var unit_unlocked: bool = _bool_world_call(&"is_unit_unlocked", [_local_player_id, unit_id], true)
				var definition: Variant = _lookup_definition(&"get_unit_definition", unit_id)
				parts.append("t:%s:%s:%s" % [
					String(unit_id), str(unit_unlocked), str(_effective_unit_cost(unit_id, definition)),
				])
				if not unit_unlocked:
					parts.append(str(_world_call(&"get_unlocking_age_definition", [unit_id])))
			if not _train_queue.is_empty() and entity_id > 0:
				parts.append("pcancel=%s" % str(_world_call(&"get_production_cancel_preview", [entity_id, -1])))
			var research_active_tech: StringName = _research_active_id
			if research_active_tech == &"":
				for entry: Dictionary in _research_entries:
					if StringName(str(entry.get("status", &""))) == &"active":
						research_active_tech = StringName(str(entry.get("tech_id", &"")))
						break
			if research_active_tech != &"":
				parts.append("rcancel=%s" % str(_world_call(
					&"get_research_cancel_preview", [_local_player_id, research_active_tech]
				)))
			if _world_has_upgrade_options() and entity_id > 0:
				parts.append("uopts=%s" % str(_world_call(&"get_upgrade_options", [entity_id, 1])))
				if _upgrade_upgrading:
					parts.append("ucancel=%s" % str(_world_call(
						&"get_upgrade_cancel_preview", [_local_player_id, entity_id]
					)))
		&"hero":
			var hero_entries: Array[Dictionary] = _hero_skill_entries()
			var hero_mounted: bool = _hero_mounted()
			parts.append("skills=%s|%d" % [
				_hero_skills_probe_signature(hero_entries, hero_mounted),
				_selection_hero_entity_id(),
			])
		&"card":
			var ctx: Dictionary = _selection_ctx
			if str(ctx.get("kind", "")) == "unit" and str(ctx.get("owner", "")) == "own":
				var selected_entity_id: int = int(ctx.get("entity_id", 0))
				if (
					selected_entity_id > 0
					and _has_world_method(&"get_ship_transport_capacity")
					and _has_world_method(&"get_ship_passenger_count")
				):
					parts.append("ship=%s|%s|%s" % [
						str(_world_call(&"get_ship_transport_capacity", [selected_entity_id])),
						str(_world_call(&"get_ship_passenger_count", [selected_entity_id])),
						_ship_cargo_manifest_text(selected_entity_id),
					])
		&"building_progress":
			var progress_ctx: Dictionary = _selection_ctx
			var cancel_entity_id: int = int(progress_ctx.get("building_entity_id", 0))
			if (
				cancel_entity_id > 0 and str(progress_ctx.get("owner", "")) == "own"
				and _has_world_method(&"get_construction_refund")
				and _has_world_method(&"can_cancel_construction")
			):
				parts.append("crefund=%s|%s" % [
					str(_world_call(&"get_construction_refund", [cancel_entity_id])),
					str(_world_call(&"can_cancel_construction", [_local_player_id, cancel_entity_id])),
				])
		_:
			pass
	return "probe:" + "|".join(parts)


func _world_owned_buildings_digest(args: Array) -> String:
	var raw: Variant = _world_call(&"get_buildings", args)
	if not (raw is Array):
		return ""
	var parts: Array[String] = []
	for raw_building: Variant in raw as Array:
		if raw_building == null or not (raw_building is Object) or not is_instance_valid(raw_building as Object):
			continue
		var building_object: Object = raw_building as Object
		var constructed: String = ""
		if building_object.has_method("is_constructed"):
			constructed = "1" if bool(building_object.call("is_constructed")) else "0"
		var alive: String = ""
		if building_object.has_method("is_alive"):
			alive = "1" if bool(building_object.call("is_alive")) else "0"
		var definition: Variant = building_object.call("get_definition") if building_object.has_method("get_definition") else null
		var building_id: String = str(_def_get(definition, "building_id", ""))
		parts.append("%d:%s:%s:%s" % [int(building_object.get("entity_id")), building_id, constructed, alive])
	return ",".join(parts)


func _menu_input_signature(context: StringName) -> String:
	return "%s\n%s\n%s" % [
		String(context), _context_key_for(context),
		_menu_state_signature() + "\n" + _menu_world_probe(context),
	]


func _resolve_context() -> StringName:
	if _combat_log_open:
		return &"log"
	if not _selection_present:
		return &"controls" if _controls_visible else &"hidden"
	var ctx: Dictionary = _selection_ctx
	var has_own_worker: bool = bool(ctx.get("has_own_worker", false))
	if not ctx.has("has_own_worker") and _build_menu_available:
		has_own_worker = _selection_ctx.is_empty()
	if has_own_worker:
		return &"worker"
	var kind: String = str(ctx.get("kind", ""))
	var owner: String = str(ctx.get("owner", ""))
	if kind == "building" or (kind.is_empty() and not _train_ids.is_empty()):
		if owner == "own" or (owner.is_empty() and ctx.is_empty()):
			var constructed: bool = bool(ctx.get("constructed", true))
			if not constructed:
				return &"building_progress"
			return &"building"
		return &"card"
	if kind == "multi":
		return &"multi"
	if _is_own_hero_selected() and not _hero_skill_entries().is_empty():
		return &"hero"
	if not ctx.is_empty():
		return &"card"
	if _build_menu_available:
		return &"worker"
	if not _train_ids.is_empty():
		return &"building"
	return &"card"


func _context_key_for(context: StringName) -> String:
	var base: String = str(_selection_ctx.get("context_key", ""))
	if base.is_empty():
		base = "%s|%s|%s" % [String(context), _selection_title, String(_active_tab)]
	return "%s|%s" % [String(context), base]


func _selected_building_info() -> Dictionary:
	var ctx: Dictionary = _selection_ctx
	var info: Dictionary = {
		"building_id": StringName(str(ctx.get("building_id", &""))),
		"entity_id": int(ctx.get("building_entity_id", 0)),
		"constructed": bool(ctx.get("constructed", true)),
		"name": str(ctx.get("title", _selection_title)),
	}
	if info["building_id"] == &"" and _train_building != null and _is_object_alive(_train_building):
		var definition: Variant = _train_building.call("get_definition")
		if definition != null:
			info["building_id"] = StringName(str(_def_get(definition, "building_id", &"")))
			var parsed_name: String = str(_def_get(definition, "display_name", "")).strip_edges()
			if not parsed_name.is_empty():
				info["name"] = parsed_name
		if info["entity_id"] == 0 and _train_building is Object:
			var raw_id: Variant = _train_building.get("entity_id")
			if raw_id is int or raw_id is float:
				info["entity_id"] = int(raw_id)
	return info


func _build_header() -> Dictionary:
	var ctx: Dictionary = _selection_ctx
	var icon_key: StringName = StringName(str(ctx.get("icon_key", &"")))
	var kicker: String = str(ctx.get("kicker", ""))
	var header_name: String = str(ctx.get("title", _selection_title))
	var hp_text: String = str(ctx.get("health_text", _selection_health))
	var hp_current: float = float(ctx.get("hp_current", 0.0))
	var hp_max: float = float(ctx.get("hp_max", 0.0))
	var status: String = str(ctx.get("status", _selection_status))
	if ctx.is_empty() and _selection_present and hp_max <= 0.0:
		var legacy_numbers: Array[float] = _parse_health_numbers(_selection_health)
		if legacy_numbers.size() >= 2:
			hp_current = legacy_numbers[0]
			hp_max = legacy_numbers[1]
	var show_hp: bool = hp_max > 0.0
	var header_status: String = SkirmishHudFormat.first_line(status, 64)
	if header_status == "Operational":
		var garrison_compact: String = _compact_garrison_header_status(status)
		if not garrison_compact.is_empty():
			header_status = "Operational · %s" % garrison_compact
	if int(ctx.get("hero_level", 0)) > 0:
		var compact: String = str(ctx.get("hero_rpg_compact", "")).strip_edges()
		if not compact.is_empty():
			header_status = compact
	return {
		"icon_key": icon_key,
		"kicker": kicker,
		"name": header_name,
		"hp_current": hp_current,
		"hp_max": hp_max,
		"hp_text": hp_text,
		"show_hp": show_hp,
		"status": header_status,
		"status_tooltip": status,
		"show_focus": _selection_present,
	}


## Short garrison line for the building selection-card header, e.g.
## "Garrison 2 / 10 · Alarm active" (drops the calm countdown suffix).
func _compact_garrison_header_status(status: String) -> String:
	for raw_line: String in status.split("\n"):
		var line: String = raw_line.strip_edges()
		var marker_at: int = line.find("Garrison ")
		if marker_at < 0:
			continue
		var compact: String = line.substr(marker_at)
		var calm_at: int = compact.find(" · Calm")
		if calm_at > 0:
			compact = compact.substr(0, calm_at)
		return compact
	return ""


func _parse_health_numbers(text: String) -> Array[float]:
	var out: Array[float] = []
	var current: String = ""
	for index: int in range(text.length()):
		var ch: String = text.substr(index, 1)
		if ch == "." or ch.is_valid_int():
			current += ch
		elif not current.is_empty():
			out.append(float(current))
			current = ""
	if not current.is_empty():
		out.append(float(current))
	return out


func _build_mode_header(icon_key: StringName, kicker: String, title: String, status: String) -> Dictionary:
	return {
		"icon_key": icon_key, "kicker": kicker, "name": title,
		"hp_current": 0.0, "hp_max": 0.0, "hp_text": "", "show_hp": false,
		"status": status, "status_tooltip": status, "show_focus": false,
	}


func _make_tab(tab_id: StringName, icon_key: StringName, tooltip: String) -> Dictionary:
	return {"id": tab_id, "icon_key": icon_key, "tooltip": tooltip}


func _controls_tab_button() -> Button:
	return _command_menu.get_tab_button(&"controls")


func _host_building_tech_ids(building_id: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	if building_id == &"":
		return result
	var raw: Variant = _world_call(&"get_technologies_for_building", [building_id])
	if raw is Array:
		for entry: Variant in raw as Array:
			result.append(StringName(str(entry)))
		return result
	for entry: Dictionary in _research_entries:
		var entry_host: StringName = StringName(str(entry.get("host_building_id", &"")))
		if entry_host == building_id:
			result.append(StringName(str(entry.get("tech_id", &""))))
	return result


func _age_host_building_id() -> StringName:
	var raw: Variant = _world_call(&"get_age_host_building_id", [1])
	if raw != null:
		var host: StringName = StringName(str(raw))
		if host != &"":
			return host
		if _next_age_name.is_empty() or not _age_advance_visible:
			return &"building.town_center"
		return &""
	if _world == null:
		return &"building.town_center"
	return &"building.town_center"


func _building_tabs(info: Dictionary) -> Array[Dictionary]:
	var tabs: Array[Dictionary] = []
	var building_id: StringName = StringName(str(info.get("building_id", &"")))
	if not _train_ids.is_empty():
		tabs.append(_make_tab(&"train", &"action.train", "Train"))
	if not _host_building_tech_ids(building_id).is_empty():
		tabs.append(_make_tab(&"research", &"action.research", "Research"))
	if building_id != &"" and _age_host_building_id() == building_id:
		tabs.append(_make_tab(&"age", get_age_icon_key(), "Age"))
	var entity_id: int = int(info.get("entity_id", 0))
	if _upgrade_visible and (_upgrade_entity_id == entity_id or entity_id <= 0):
		tabs.append(_make_tab(&"upgrade", &"action.upgrade", "Upgrade"))
	if building_id == &"building.town_center" and _hero_recall_supported():
		tabs.append(_make_tab(&"hero", &"action.recall_hero", "Hero"))
	if (
		GarrisonCatalog.is_host(building_id) and entity_id > 0
		and bool(info.get("constructed", true))
		and str(_selection_ctx.get("owner", "")) == "own"
	):
		tabs.append(_make_tab(&"garrison", &"action.hud", "Garrison"))
	if _controls_visible:
		tabs.append(_make_tab(&"controls", &"action.help", "Controls"))
	return tabs


func _worker_tabs() -> Array[Dictionary]:
	var tabs: Array[Dictionary] = [
		_make_tab(&"build", &"action.build", "Build"),
		_make_tab(&"worker", &"action.specialize", "Worker"),
		_make_tab(&"plant", &"action.plant", "Plant"),
	]
	if _controls_visible:
		tabs.append(_make_tab(&"controls", &"action.help", "Controls"))
	return tabs


func _build_menu_view(context: StringName = &"") -> Dictionary:
	if context == &"":
		context = _resolve_context()
	var view: Dictionary = {
		"visible": context != &"hidden",
		"context": context,
		"context_key": _context_key_for(context),
		"mode": "grid",
		"header": {},
		"tabs": [],
		"active_tab": &"",
		"tiles": [],
		"list_key": "",
		"detail": {},
		"status": {},
	}
	if context == &"hidden":
		view["header"] = {"icon_key": &"", "kicker": "", "name": "", "hp_text": "", "show_hp": false, "status": "", "show_focus": false}
		return view
	view["header"] = _build_header()
	if context == &"log":
		if not _selection_present:
			view["header"] = _build_mode_header(&"action.log", "Skirmish", "Combat Log", "Newest first · Esc closes")
		return _fill_log_view(view)
	if context == &"controls":
		if not _selection_present:
			view["header"] = _build_mode_header(&"action.help", "Help", "Controls", "Keys and mouse shortcuts")
		return _fill_controls_view(view)
	if context == &"worker" or context == &"building" or context == &"multi":
		return _build_sectioned_view(context, view)
	if context == &"hero":
		if _is_own_hero_selected() and not _hero_skill_entries().is_empty():
			return _build_sectioned_view(context, view)
		return _fill_card_view(view)
	if context == &"building_progress":
		return _fill_building_progress_view(view)
	if bool(_stance_context().get("supported", false)):
		return _build_sectioned_view(context, view)
	return _fill_card_view(view)


## Builds all tab contents once so the command menu can render them side by side
## as framed HUD sections (no tab switching). The focused/active section is
## copied into legacy view fields for HUD compatibility helpers.
func _build_sectioned_view(context: StringName, view: Dictionary) -> Dictionary:
	var tabs: Array[Dictionary] = []
	var info: Dictionary = {}
	match context:
		&"worker":
			tabs = _worker_tabs()
		&"building":
			info = _selected_building_info()
			tabs = _building_tabs(info)
		&"multi":
			tabs = [
				_make_tab(&"units", &"action.focus", "Units"),
				_make_tab(&"orders", &"action.stop", "Orders"),
			]
		&"hero":
			tabs = _hero_tabs()
		_:
			var icon_key: StringName = StringName(str((_selection_ctx as Dictionary).get("icon_key", &"action.help")))
			tabs = [
				_make_tab(&"info", icon_key if icon_key != &"" else &"action.focus", "Info"),
				_make_tab(&"orders", &"action.stop", "Orders"),
			]
	if tabs.is_empty():
		return _fill_card_view(view) if context == &"card" else view
	var ids: Array[StringName] = _tab_ids(tabs)
	var active: StringName = _active_tab
	if context == &"multi":
		active = &"orders" if _active_tab == &"orders" else &"units"
	elif context == &"card":
		active = &"orders" if _active_tab == &"orders" else &"info"
	elif not ids.has(active) or (active == &"controls" and not _controls_visible):
		active = ids[0]
	var saved_tab: StringName = _active_tab
	var all_sections: Array[Dictionary] = []
	var visible_sections: Array[Dictionary] = []
	var visible_tabs: Array[Dictionary] = []
	for tab: Dictionary in tabs:
		var tab_id: StringName = StringName(str(tab.get("id", &"")))
		_active_tab = tab_id
		var section_view: Dictionary = {
			"visible": bool(view.get("visible", true)),
			"context": context,
			"context_key": str(view.get("context_key", "")),
			"mode": "grid",
			"header": view.get("header", {}),
			"tabs": tabs,
			"active_tab": tab_id,
			"tiles": [],
			"list_key": "",
			"detail": {},
			"status": {},
		}
		var filled: Dictionary = {}
		match context:
			&"worker":
				filled = _fill_worker_view(section_view)
			&"building":
				filled = _fill_building_view(section_view)
			&"multi":
				filled = _fill_multi_view(section_view)
			&"hero":
				filled = _fill_hero_view(section_view)
			_:
				filled = _fill_card_view(section_view)
		var section: Dictionary = {
			"id": tab_id,
			"title": str(tab.get("tooltip", String(tab_id))),
			"icon_key": StringName(str(tab.get("icon_key", &"action.help"))),
			"has_tab": false,
			"tab": true,
			"mode": str(filled.get("mode", "grid")),
			"tiles": filled.get("tiles", []),
			"list_key": str(filled.get("list_key", "")),
			"detail": filled.get("detail", {}),
			"status": filled.get("status", {}),
		}
		all_sections.append(section)
		var raw_tiles: Variant = section.get("tiles", [])
		var has_tiles: bool = raw_tiles is Array and not (raw_tiles as Array).is_empty()
		if has_tiles:
			visible_tabs.append(tab)
			visible_sections.append(section)
	_active_tab = saved_tab
	# Empty categories are hidden from the HUD entirely (no blank frames).
	if visible_sections.is_empty():
		view["tabs"] = []
		view["active_tab"] = &""
		view["sections"] = []
		view["mode"] = str(view.get("mode", "list"))
		view["tiles"] = []
		return view
	var visible_ids: Array[StringName] = _tab_ids(visible_tabs)
	if not visible_ids.has(active):
		active = visible_ids[0]
	var has_multiple: bool = visible_sections.size() > 1
	for section: Dictionary in visible_sections:
		section["has_tab"] = has_multiple
	view["tabs"] = visible_tabs
	view["active_tab"] = active
	view["sections"] = visible_sections
	for section: Dictionary in visible_sections:
		if StringName(str(section.get("id", &""))) == active:
			for field: String in ["mode", "tiles", "list_key", "detail", "status"]:
				view[field] = section.get(field, view.get(field))
			break
	return view

func _tab_ids(tabs: Array[Dictionary]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for tab: Dictionary in tabs:
		ids.append(StringName(str(tab.get("id", &""))))
	return ids


func _fill_worker_view(view: Dictionary) -> Dictionary:
	var tabs: Array[Dictionary] = _worker_tabs()
	var ids: Array[StringName] = _tab_ids(tabs)
	var tab: StringName = _active_tab
	if not ids.has(tab) or (tab == &"controls" and not _controls_visible):
		tab = &"build"
	view["tabs"] = tabs
	view["active_tab"] = tab
	if tab == &"worker":
		return _fill_worker_tab(view)
	if tab == &"plant":
		return _fill_plant_tab(view)
	if tab == &"controls":
		return _fill_controls_view(view)
	return _fill_build_tab(view)


func _make_plant_sapling_tile() -> Dictionary:
	var cost: Dictionary = TreePlantingRules.get_cost()
	var can_afford: bool = _can_afford(cost)
	var state_text: String = "%d food  ·  grows in %s" % [TreePlantingRules.FOOD_COST, TreePlantingRules.format_grow_time()]
	if not can_afford:
		state_text = _not_enough_text(cost)
	return {
		"id": "order:plant_sapling", "action": &"order_mode", "icon_key": &"action.plant",
		"name": "Plant Sapling", "meta": {"mode": &"plant_sapling"}, "cost": cost,
		"state": "normal", "dim": not can_afford, "disabled": false, "badge": "",
		"tooltip": SkirmishHudFormat.format_tile_tooltip(
			"Plant Sapling", cost,
			"Send a selected Worker to plant a neutral, walk-through sapling that grows into a harvestable tree after %s. Left-click valid ground; right-click/Esc cancels." % TreePlantingRules.format_grow_time(),
			state_text
		),
		"state_text": state_text,
		"hint": "Worker walks to site · neutral tree in %s" % TreePlantingRules.format_grow_time(),
	}


## Worker "Plant" tab: one ground-target action that enters the plant-sapling
## command cursor mode (nearest selected Worker walks to the spot; neutral
## sapling; food cost; 3 minute growth).
func _fill_plant_tab(view: Dictionary) -> Dictionary:
	var tile: Dictionary = _make_plant_sapling_tile()
	if not _can_afford(TreePlantingRules.get_cost()):
		view["mode"] = "grid"
		view["tiles"] = [tile]
		view["list_key"] = "%s|plant|blocked" % str(view.get("context_key", ""))
		view["detail"] = {
			"title": "Plant", "cost": TreePlantingRules.get_cost(),
			"state": _not_enough_text(TreePlantingRules.get_cost()),
			"hint": "Saplings are walk-through and need %s to grow." % TreePlantingRules.format_grow_time(),
		}
		view["status"] = {
			"icon_key": &"action.plant", "progress": -1.0,
			"text": "Not enough food to plant a sapling",
			"tooltip": TreePlantingRules.get_not_enough_feedback(),
		}
		return view
	view["mode"] = "grid"
	view["tiles"] = [tile]
	view["list_key"] = "%s|plant|ready" % str(view.get("context_key", ""))
	view["detail"] = {
		"title": "Plant Sapling", "cost": TreePlantingRules.get_cost(),
		"state": "Click ground to send a Worker — grows in %s" % TreePlantingRules.format_grow_time(),
		"hint": "Worker walks to the spot; the sapling is neutral; mature trees block movement and give wood",
	}
	view["status"] = {
		"icon_key": &"action.plant", "progress": -1.0,
		"text": "Send a Worker to plant a neutral sapling (%d food, %s to grow)" % [TreePlantingRules.FOOD_COST, TreePlantingRules.format_grow_time()],
		"tooltip": "Sends the nearest selected Worker to the spot. On arrival %d food is spent, a neutral walk-through sapling grows into a standing tree after %s." % [
			TreePlantingRules.FOOD_COST, TreePlantingRules.format_grow_time()
		],
	}
	return view


func press_plant_sapling_button() -> bool:
	if not is_node_ready():
		return false
	var button: Button = _command_menu.get_tile_button("order:plant_sapling")
	if button == null or button.disabled:
		return false
	button.pressed.emit()
	return true


func _fill_build_tab(view: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	var ids: Array[StringName] = _resolve_buildable_ids()
	for building_id: StringName in ids:
		tiles.append(_make_build_tile(building_id))
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|build|%s" % [str(view.get("context_key", "")), ",".join(_string_ids(ids))]
	var active_name: String = ""
	if _build_mode_id != &"":
		active_name = _building_display_name(_build_mode_id)
	var hint_line: String = SkirmishHudFormat.first_line(_build_hint_text, 44)
	if _build_mode_id != &"":
		view["detail"] = {
			"title": active_name, "cost": get_building_cost(_build_mode_id),
			"state": "Placing — click to cancel", "hint": "LMB place · Esc cancel",
		}
		view["status"] = {
			"icon_key": _build_mode_id, "progress": -1.0,
			"text": hint_line if not hint_line.is_empty() else "Placing %s" % active_name,
			"tooltip": _build_hint_text, "emphasis": true,
		}
	else:
		view["detail"] = {
			"title": "Build", "cost": {}, "state": "Pick a building to place",
			"hint": "Dimmed tiles need resources or an age",
		}
		view["status"] = {
			"icon_key": &"action.build", "progress": -1.0,
			"text": hint_line if not hint_line.is_empty() else "Pick a building to place",
			"tooltip": _build_hint_text if not _build_hint_text.is_empty() else "Pick a building to place",
		}
	return view


func _fill_worker_tab(view: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	var tile_ids: Array[String] = []
	for option: Dictionary in _spec_options:
		var spec_id: StringName = StringName(str(option.get("spec_id", &"")))
		if spec_id == &"":
			continue
		var display_name: String = str(option.get("display_name", String(spec_id))).strip_edges()
		var description: String = str(option.get("description", "")).strip_edges()
		var bonus: String = str(option.get("bonus_summary", "")).strip_edges()
		var drawback: String = str(option.get("drawback_summary", "")).strip_edges()
		var terms: String = SkirmishHudFormat.format_specialization_terms(bonus, drawback)
		var icon_key: StringName = spec_id if SkirmishHudIcons.is_known_key(spec_id) else StringName("specialization.%s" % String(spec_id))
		var raw_cost: Variant = option.get("cost", {})
		var cost: Dictionary = raw_cost as Dictionary if raw_cost is Dictionary else {}
		var block: String = "" if _can_afford(cost) else _not_enough_text(cost)
		var state_text: String = block if not block.is_empty() else (terms if not terms.is_empty() else "Click to specialize")
		var tooltip_state: String = state_text if block.is_empty() else ("%s\n%s" % [terms, block] if not terms.is_empty() else block)
		var tile_id: String = "spec:%s" % String(spec_id)
		tile_ids.append(tile_id)
		tiles.append({
			"id": tile_id, "action": &"specialize", "icon_key": icon_key, "name": display_name,
			"meta": {"specialization_id": spec_id},
			"cost": cost, "state": "normal", "dim": not block.is_empty(), "disabled": false,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(display_name, cost, description, tooltip_state),
			"state_text": state_text, "hint": terms if not block.is_empty() else "",
		})
	for option: Dictionary in _drill_options:
		var building_entity_id: int = int(option.get("building_entity_id", 0))
		var unit_id: StringName = StringName(str(option.get("unit_id", &"")))
		if building_entity_id <= 0 or unit_id == &"":
			continue
		var unit_name: String = str(option.get("unit_name", String(unit_id))).strip_edges()
		var building_name: String = str(option.get("building_name", str(option.get("building_id", "")))).strip_edges()
		var raw_cost: Variant = option.get("cost", {})
		var cost: Dictionary = raw_cost as Dictionary if raw_cost is Dictionary else {}
		var block: String = ""
		if not _bool_world_call(&"is_unit_unlocked", [1, unit_id], true):
			block = _unlock_block_text(unit_id)
		elif not _can_afford(cost):
			block = _not_enough_text(cost)
		var state_text: String = block if not block.is_empty() else "Drill at %s (%.1fs)" % [building_name, float(option.get("time", 0.0))]
		var tile_id: String = "drill:%d:%s" % [building_entity_id, String(unit_id)]
		tile_ids.append(tile_id)
		tiles.append({
			"id": tile_id, "action": &"drill", "icon_key": unit_id, "name": unit_name,
			"meta": {"unit_id": unit_id, "building_id": building_entity_id, "building_entity_id": building_entity_id, "building_definition_id": StringName(str(option.get("building_id", &"")))},
			"cost": cost, "state": "normal", "dim": not block.is_empty(), "disabled": false,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(unit_name, cost, "Drill at %s" % building_name, state_text),
			"state_text": state_text, "hint": "",
		})
	if (
		_has_world_method(&"get_repair_info") and _has_world_method(&"get_buildings")
		and bool(_selection_ctx.get("has_own_worker", false))
	):
		var buildings_raw: Variant = _world_call(&"get_buildings", [_local_player_id])
		if buildings_raw is Array:
			for raw_building: Variant in buildings_raw as Array:
				if raw_building == null or not (raw_building is Object):
					continue
				var building_object: Object = raw_building as Object
				if not is_instance_valid(building_object):
					continue
				if building_object.has_method("is_constructed") and not bool(building_object.call("is_constructed")):
					continue
				if int(building_object.get("owner_player_id")) != _local_player_id:
					continue
				var repair_entity_id: int = int(building_object.get("entity_id"))
				var repair_raw: Variant = _world_call(&"get_repair_info", [repair_entity_id, _local_player_id])
				if not (repair_raw is Dictionary):
					continue
				var repair_info: Dictionary = repair_raw as Dictionary
				var repair_health: float = float(repair_info.get("health", 0.0))
				var repair_max: float = float(repair_info.get("max_health", 0.0))
				if not RepairRules.is_damaged(repair_health, repair_max):
					continue
				var repair_name: String = str(repair_info.get("name", "Building")).strip_edges()
				if repair_name.is_empty():
					repair_name = "Building"
				var repair_building_id: StringName = StringName(str(repair_info.get("building_id", &"")))
				var raw_repair_cost: Variant = repair_info.get("cost", {})
				var repair_cost: Dictionary = _normalize_cost_entries(raw_repair_cost as Dictionary) if raw_repair_cost is Dictionary else {}
				var repair_reason: StringName = StringName(str(repair_info.get("reason", &"")))
				var repair_ok: bool = bool(repair_info.get("ok", false))
				var repair_block: String = ""
				if repair_reason == &"repair_in_progress":
					repair_block = "Repairing — %d HP left" % int(ceilf(float(repair_info.get("remaining_hp", 0.0))))
				elif not repair_ok:
					repair_block = _lifecycle_block_text(repair_reason)
				elif not _can_afford(repair_cost):
					repair_block = _not_enough_text(repair_cost)
				var repair_missing: int = int(ceilf(float(repair_info.get("missing_health", 0.0))))
				var repair_state_text: String = repair_block
				if repair_state_text.is_empty():
					repair_state_text = "Repair %d HP — %s" % [repair_missing, SkirmishHudFormat.format_cost(repair_cost)]
				var repair_tile_id: String = "repair:%d" % repair_entity_id
				tile_ids.append(repair_tile_id)
				tiles.append({
					"id": repair_tile_id, "action": &"repair",
					"icon_key": repair_building_id if repair_building_id != &"" else &"action.build",
					"name": "Repair %s" % repair_name,
					"meta": {"building_entity_id": repair_entity_id, "building_id": repair_building_id},
					"cost": repair_cost, "state": "normal", "dim": not repair_block.is_empty(),
					"disabled": false,
					"tooltip": SkirmishHudFormat.format_tile_tooltip(
						"Repair %s" % repair_name, repair_cost,
						"Restores up to %d HP over time using the selected Workers' build power." % repair_missing,
						repair_state_text
					),
					"state_text": repair_state_text, "hint": "",
				})
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|worker|%s" % [str(view.get("context_key", "")), ",".join(tile_ids)]
	view["detail"] = {
		"title": "Worker", "cost": {},
		"state": "Specialize or worker conversion" if not tiles.is_empty() else "No worker actions",
		"hint": "Workers only convert into worker types",
	}
	view["status"] = {
		"icon_key": &"action.specialize", "progress": -1.0,
		"text": "Specialize / worker conversion" if not tiles.is_empty() else "No worker actions yet",
		"tooltip": "Specialize this Worker or convert it into a worker type (never a soldier).",
	}
	return view


func _string_ids(ids: Array) -> Array[String]:
	var out: Array[String] = []
	for entry: Variant in ids:
		out.append(str(entry))
	return out


func _fill_building_view(view: Dictionary) -> Dictionary:
	var info: Dictionary = _selected_building_info()
	var tabs: Array[Dictionary] = _building_tabs(info)
	var ids: Array[StringName] = _tab_ids(tabs)
	var tab: StringName = _active_tab
	if not ids.has(tab) or (tab == &"controls" and not _controls_visible):
		tab = &"" if ids.is_empty() else ids[0]
	view["tabs"] = tabs
	view["active_tab"] = tab
	view["context_key"] = _context_key_for(&"building")
	if tab == &"train":
		return _fill_train_tab(view, info)
	if tab == &"research":
		return _fill_research_tab(view, info)
	if tab == &"age":
		return _fill_age_tab(view, info)
	if tab == &"upgrade":
		return _fill_upgrade_tab(view, info)
	if tab == &"hero":
		return _fill_hero_recall_tab(view, info)
	if tab == &"garrison":
		return _fill_garrison_tab(view, info)
	if tab == &"controls":
		return _fill_controls_view(view)
	return _fill_building_card(view, info)


func _garrison_state_for_host(entity_id: int, building_id: StringName = &"") -> Dictionary:
	var raw: Variant = _world_call(&"get_garrison_state", [entity_id])
	if raw is Dictionary and not (raw as Dictionary).is_empty():
		return raw as Dictionary
	return {
		"host": entity_id, "host_entity_id": entity_id, "active": false,
		"danger": false, "calm_remaining": 0.0,
		"capacity": GarrisonCatalog.get_capacity(building_id),
		"worker_count": 0, "workers": [],
	}


func _fill_garrison_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var entity_id: int = int(info.get("entity_id", 0))
	var garrison_building_id: StringName = StringName(str(info.get("building_id", &"")))
	var state: Dictionary = _garrison_state_for_host(entity_id, garrison_building_id)
	var tile_id: String = GarrisonAlarmRules.get_tile_id()
	var label: String = GarrisonAlarmRules.format_tile_label(state)
	var hotkey: String = KeyBindingService.get_primary_key_label(&"garrison_alarm")
	var tooltip: String = GarrisonAlarmRules.format_tooltip(state, hotkey)
	var status_text: String = GarrisonAlarmRules.format_hud_status(state)
	var worker_count: int = int(state.get("worker_count", 0))
	var occupant_rows: Array[Dictionary] = _garrison_occupant_rows(entity_id)
	var occupant_summary: String = get_garrison_occupant_summary(entity_id)
	if worker_count > 0 and not occupant_summary.is_empty():
		status_text = "%s  ·  Inside: %s" % [status_text, occupant_summary]
	var tiles: Array[Dictionary] = [{
		"id": tile_id, "action": &"garrison_alarm", "icon_key": &"action.hud",
		"name": label, "meta": {"host_entity_id": entity_id},
		"cost": {}, "state": "normal", "dim": false, "disabled": false,
		"tooltip": tooltip, "state_text": status_text, "hint": "", "key_text": hotkey,
	}]
	for occupant_row: Dictionary in occupant_rows:
		var occ_unit_id: StringName = occupant_row.get("unit_id", &"") as StringName
		var occ_count: int = int(occupant_row.get("count", 1))
		var occ_name: String = str(occupant_row.get("name", "Unit"))
		tiles.append({
			"id": "garrison_occupant:%s" % String(occ_unit_id), "action": &"",
			"icon_key": occ_unit_id if occ_unit_id != &"" else &"action.focus",
			"name": occ_name, "meta": {"unit_id": occ_unit_id, "count": occ_count},
			"cost": {}, "state": "selected", "dim": false, "disabled": true,
			"badge": "×%d" % occ_count if occ_count > 1 else "",
			"tooltip": "%s inside this building." % occ_name,
			"state_text": "%d inside" % occ_count, "hint": "", "text": occ_name,
		})
	if worker_count > 0 and _has_world_method(&"request_release_garrison_occupants"):
		var release_id: String = get_garrison_release_tile_id(entity_id)
		tiles.append({
			"id": release_id, "action": &"release_garrison", "icon_key": &"action.focus",
			"name": "Release Occupants", "meta": {"host_entity_id": entity_id},
			"cost": {}, "state": "normal", "dim": false, "disabled": false,
			"badge": "×%d" % worker_count,
			"tooltip": "Unload all %d occupant(s) from this building onto the battlefield." % worker_count,
			"state_text": "Unload %d occupant(s)" % worker_count, "hint": "", "key_text": "",
		})
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|garrison|%d|%s|%d|%s|%s" % [
		str(view.get("context_key", "")), entity_id, label,
		worker_count, status_text, occupant_summary,
	]
	view["detail"] = {
		"title": "Garrison", "cost": {},
		"state": status_text,
		"hint": "Shelters own Workers inside the effective aura (linked tower auras included). Release Occupants unloads them on demand.",
	}
	view["status"] = {
		"icon_key": &"action.hud", "progress": -1.0,
		"text": status_text, "tooltip": tooltip,
	}
	return view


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
	return _world != null and is_instance_valid(_world) and _world.has_method(&"can_recall_hero")


func _hero_recall_snapshot() -> Dictionary:
	var raw: Variant = _world_call(&"can_recall_hero", [_local_player_id])
	if raw is Dictionary:
		return raw as Dictionary
	return {}


func _hero_recall_cost(raw: Variant) -> Dictionary:
	var cost: Dictionary = {}
	if raw is Dictionary:
		for kind: String in ["gold", "food"]:
			var amount: int = int((raw as Dictionary).get(kind, 0))
			if amount > 0:
				cost[kind] = amount
	return cost


func _hero_recall_missing_text(missing: Variant, cost: Dictionary) -> String:
	var parts: Array[String] = []
	if missing is Dictionary:
		for kind: String in ["gold", "food"]:
			var amount: int = int((missing as Dictionary).get(kind, 0))
			if amount > 0:
				parts.append("%d %s" % [amount, kind])
	if parts.is_empty():
		return _not_enough_text(cost)
	return "Need %s" % ", ".join(parts)


func _fill_hero_recall_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var snapshot: Dictionary = _hero_recall_snapshot()
	if snapshot.is_empty():
		return _fill_building_card(view, info)
	var tile_id: String = "recall_hero"
	var ok: bool = bool(snapshot.get("ok", false))
	var reason: StringName = StringName(str(snapshot.get("reason", &"")))
	var hero_name: String = str(snapshot.get("hero_name", "")).strip_edges()
	if hero_name.is_empty():
		hero_name = "Hero"
	var cost: Dictionary = _hero_recall_cost(snapshot.get("cost", {}))
	var missing: Variant = snapshot.get("missing", {})
	var title: String = "%s Recall" % hero_name
	var state_text: String = ""
	if ok:
		state_text = "Recall to Town Center"
	else:
		match reason:
			&"hero_alive":
				state_text = "Hero is alive"
			&"no_fallen_hero":
				state_text = "No fallen hero"
			&"not_enough_resources":
				state_text = _hero_recall_missing_text(missing, cost)
			_:
				state_text = SkirmishHudFormat.describe_reason(reason).trim_suffix(".")
				if state_text.is_empty():
					state_text = "Unavailable"
	var dim: bool = not ok
	var description: String = "Recall your fallen hero beside your Town Center."
	var tooltip: String = SkirmishHudFormat.format_tile_tooltip(title, cost, description, state_text)
	var tile: Dictionary = {
		"id": tile_id, "action": &"recall_hero", "icon_key": &"action.recall_hero",
		"name": title, "cost": cost, "cost_text": SkirmishHudFormat.format_compact_cost(cost),
		"meta": {
			"hero_id": snapshot.get("hero_id", &""),
			"town_center_id": int(snapshot.get("town_center_id", 0)),
			"entity_id": int(info.get("entity_id", 0)),
		},
		"state": "normal", "dim": dim, "disabled": dim, "progress": -1.0, "badge": "",
		"tooltip": tooltip, "state_text": state_text, "hint": "",
	}
	view["mode"] = "grid"
	view["tiles"] = [tile]
	view["list_key"] = "%s|hero|%s" % [str(view.get("context_key", "")), tile_id]
	view["detail"] = {
		"title": title, "cost": cost, "state": state_text,
		"hint": "Recalls your fallen hero at the Town Center",
	}
	view["status"] = {
		"icon_key": &"action.recall_hero", "progress": -1.0,
		"text": SkirmishHudFormat.first_line(state_text, 36), "tooltip": state_text,
		"emphasis": ok,
	}
	return view


func _fill_building_card(view: Dictionary, info: Dictionary) -> Dictionary:
	var ctx: Dictionary = _selection_ctx
	var icon_key: StringName = StringName(str(ctx.get("icon_key", &"")))
	var raw_status: String = str(ctx.get("status", _selection_status))
	if raw_status.strip_edges().is_empty():
		raw_status = _selection_status
	var lines: Array[String] = _card_body_lines(raw_status, str(info.get("name", _selection_title)))
	var rows: Array[Dictionary] = []
	for index: int in range(lines.size()):
		rows.append({
			"id": "info:%d" % index, "action": &"", "icon_key": icon_key if icon_key != &"" else &"action.help",
			"text": lines[index], "tooltip": lines[index], "key_text": "",
			"state": "normal", "dim": false, "disabled": false,
		})
	view["mode"] = "list"
	view["tiles"] = rows
	view["list_key"] = "%s|card|%s|%s" % [str(view.get("context_key", "")), "|".join(lines), _context_hint_text]
	if _context_hint_text.is_empty():
		view["detail"] = {}
	else:
		view["detail"] = {
			"title": "Context order", "cost": {}, "state": "Cursor action",
			"hint": _context_hint_text,
		}
	view["status"] = {"icon_key": &"", "progress": -1.0, "text": "", "tooltip": raw_status}
	return view


func _fill_building_progress_view(view: Dictionary) -> Dictionary:
	var ctx: Dictionary = _selection_ctx
	var progress: float = clampf(float(ctx.get("build_progress", 0.0)), 0.0, 1.0)
	var caption: String = "Under construction %s" % SkirmishHudFormat.format_progress_caption(progress)
	var icon_key: StringName = StringName(str(ctx.get("icon_key", &"")))
	var rows: Array[Dictionary] = [{
		"id": "info:0", "action": &"", "icon_key": &"action.build",
		"text": caption, "tooltip": caption, "key_text": "",
		"state": "normal", "dim": false, "disabled": false,
	}]
	var hint_row: String = "Right-click with Workers to help build"
	rows.append({
		"id": "info:1", "action": &"", "icon_key": icon_key if icon_key != &"" else &"action.build",
		"text": hint_row, "tooltip": hint_row, "key_text": "",
		"state": "normal", "dim": false, "disabled": false,
	})
	var cancel_entity_id: int = int(ctx.get("building_entity_id", 0))
	if (
		cancel_entity_id > 0 and str(ctx.get("owner", "")) == "own"
		and _has_world_method(&"get_construction_refund")
		and _has_world_method(&"can_cancel_construction")
	):
		var refund_raw: Variant = _world_call(&"get_construction_refund", [cancel_entity_id])
		var refund: Dictionary = _normalize_cost_entries(refund_raw as Dictionary) if refund_raw is Dictionary else {}
		var check_raw: Variant = _world_call(&"can_cancel_construction", [_local_player_id, cancel_entity_id])
		var can_cancel: bool = true
		if check_raw is Dictionary:
			can_cancel = bool((check_raw as Dictionary).get("ok", false))
		var refund_text: String = SkirmishHudFormat.format_cost(refund)
		var cancel_text: String = "Cancel construction (refund %s)" % refund_text
		rows.append({
			"id": "cancel_construction", "action": &"cancel_construction", "icon_key": &"action.close",
			"text": cancel_text,
			"tooltip": "Cancel this construction site and refund %s." % refund_text,
			"key_text": "", "state": "normal", "dim": not can_cancel, "disabled": false,
			"meta": {"building_entity_id": cancel_entity_id},
		})
	view["mode"] = "list"
	view["tiles"] = rows
	view["list_key"] = "%s|build_progress" % str(view.get("context_key", ""))
	view["detail"] = {}
	view["status"] = {
		"icon_key": &"action.build", "progress": progress, "text": caption,
		"tooltip": caption, "emphasis": true,
	}
	return view


func _fill_train_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	var queue_ids: Array[StringName] = []
	for raw_entry: Variant in _train_queue:
		if raw_entry is Dictionary:
			queue_ids.append(StringName(str((raw_entry as Dictionary).get("unit_id", &""))))
		else:
			queue_ids.append(StringName(str(raw_entry)))
	var queue_limit: int = SkirmishProductionService.MAX_QUEUE_LENGTH
	var queue_full: bool = _train_queue.size() >= queue_limit
	var list_parts: Array[String] = []
	var unit_names: Dictionary = {}
	for unit_id: StringName in _train_ids:
		var definition: Variant = _lookup_definition(&"get_unit_definition", unit_id)
		var unit_name: String = _unit_display_name(unit_id)
		unit_names[unit_id] = unit_name
		var cost: Dictionary = _effective_unit_cost(unit_id, definition)
		var description: String = _definition_text(definition, "description")
		var pop_cost: int = int(definition.get("population_cost")) if definition != null else 1
		var block: String = ""
		if not _bool_world_call(&"is_unit_unlocked", [_local_player_id, unit_id], true):
			block = _unlock_block_text(unit_id)
		elif not _can_afford(cost):
			block = _not_enough_text(cost)
		elif _population_capped_for(pop_cost):
			block = "Population cap reached"
		elif queue_full:
			block = "Queue full"
		var is_active: bool = not queue_ids.is_empty() and queue_ids[0] == unit_id
		var queued_count: int = queue_ids.count(unit_id)
		var state: String = "normal"
		var dim: bool = false
		var disabled: bool = false
		var progress: float = -1.0
		var badge: String = ""
		var queue_block: String = block
		if is_active:
			state = "active"
			progress = _train_progress
			badge = "%d%%" % int(round(_train_progress * 100.0))
			# An active training tile stays clickable while another unit can be
			# queued behind it (repeat clicks fill the queue); only hard blocks
			# (queue full / cost / population / lock) disable it.
			disabled = not queue_block.is_empty()
			dim = false
			if queue_block.is_empty():
				block = "Training — %s · Click to queue another" % SkirmishHudFormat.format_progress_caption(_train_progress)
			else:
				block = queue_block
		elif not block.is_empty():
			dim = true
		elif queued_count > 0:
			badge = "×%d" % queued_count
		var state_text: String = block if not block.is_empty() else "Click to train"
		list_parts.append(String(unit_id))
		tiles.append({
			"id": String(unit_id), "action": &"train", "icon_key": unit_id, "name": unit_name,
			"meta": {"unit_id": unit_id},
			"cost": cost, "state": state, "dim": dim, "disabled": disabled, "progress": progress,
			"badge": badge,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(unit_name, cost, description, state_text),
			"state_text": state_text, "hint": "",
		})
	var train_entity_id: int = int(info.get("entity_id", 0))
	if not _train_queue.is_empty() and train_entity_id > 0 and _has_world_method(&"get_production_cancel_preview"):
		var preview_raw: Variant = _world_call(&"get_production_cancel_preview", [train_entity_id, -1])
		if preview_raw is Dictionary and bool((preview_raw as Dictionary).get("ok", false)):
			var preview: Dictionary = preview_raw as Dictionary
			var raw_refund: Variant = preview.get("cost", {})
			var refund: Dictionary = _normalize_cost_entries(raw_refund as Dictionary) if raw_refund is Dictionary else {}
			var cancel_unit_name: String = str(preview.get("unit_name", "unit")).strip_edges()
			if cancel_unit_name.is_empty():
				cancel_unit_name = "unit"
			var refund_text: String = SkirmishHudFormat.format_cost(refund)
			var was_front: bool = bool(preview.get("was_front", false))
			var cancel_title: String = "Cancel Active" if was_front else "Cancel Last"
			# Always request index -1 (last at execution time) so a stale snapshot
			# cannot target the wrong slot after the queue progressed.
			var cancel_index: int = -1
			var cancel_tile_id: String = "cancel_production"
			list_parts.append(cancel_tile_id)
			tiles.append({
				"id": cancel_tile_id, "action": &"cancel_production", "icon_key": &"action.close",
				"name": cancel_title,
				"meta": {
					"building_entity_id": train_entity_id, "index": cancel_index,
					"unit_id": preview.get("unit_id", &""),
				},
				"cost": {}, "state": "normal", "dim": false, "disabled": false,
				"tooltip": "Cancel %s — refund %s." % [cancel_unit_name, refund_text],
				"state_text": "Refund %s" % refund_text, "hint": "",
			})
	_train_queue_text = SkirmishHudFormat.format_short_queue_text(_train_queue, _train_progress, unit_names)
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|train|%s" % [str(view.get("context_key", "")), ",".join(list_parts)]
	view["detail"] = {
		"title": "Train", "cost": {}, "state": "Queue %d/%d" % [_train_queue.size(), queue_limit],
		"hint": "Dimmed tiles need resources, housing or queue space",
	}
	view["status"] = {
		"icon_key": &"action.train",
		"progress": _train_progress if not _train_queue.is_empty() else -1.0,
		"text": _train_queue_text, "tooltip": _train_queue_text,
		"emphasis": not _train_queue.is_empty(),
	}
	return view


func _find_research_entry(tech_id: StringName) -> Dictionary:
	for entry: Dictionary in _research_entries:
		if StringName(str(entry.get("tech_id", &""))) == tech_id:
			return entry
	return {}


func _synthesize_research_entry(tech_id: StringName) -> Dictionary:
	var definition: Variant = _lookup_definition(&"get_technology_definition", tech_id)
	if definition == null:
		return {}
	var display_name: String = str(_def_get(definition, "display_name", "")).strip_edges()
	if display_name.is_empty():
		display_name = String(tech_id)
	var cost: Dictionary = _definition_cost(definition)
	return {
		"tech_id": tech_id, "display_name": display_name,
		"description": str(_def_get(definition, "description", "")),
		"cost": cost, "cost_text": SkirmishHudFormat.format_compact_cost(cost),
		"status": &"locked", "status_text": "Unavailable", "host_building_id": tech_id,
		"icon_key": tech_id,
	}


func _fill_research_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var building_id: StringName = StringName(str(info.get("building_id", &"")))
	var tech_ids: Array[StringName] = _host_building_tech_ids(building_id)
	var tiles: Array[Dictionary] = []
	var list_parts: Array[String] = []
	var active_tech_id: StringName = &""
	for tech_id: StringName in tech_ids:
		if tech_id == &"":
			continue
		var entry: Dictionary = _find_research_entry(tech_id)
		if entry.is_empty():
			entry = _synthesize_research_entry(tech_id)
		if entry.is_empty():
			continue
		var display_name: String = str(entry.get("display_name", String(tech_id))).strip_edges()
		var description: String = str(entry.get("description", "")).strip_edges()
		var raw_cost: Variant = entry.get("cost", {})
		var cost: Dictionary = raw_cost as Dictionary if raw_cost is Dictionary else {}
		var status: StringName = StringName(str(entry.get("status", &"locked")))
		var status_text: String = str(entry.get("status_text", "")).strip_edges()
		var is_active: bool = status == &"active" or tech_id == _research_active_id
		var state: String = "normal"
		var dim: bool = false
		var disabled: bool = false
		var progress: float = -1.0
		var badge: String = ""
		var state_text: String = ""
		if status == &"researched":
			state = "researched"
			disabled = true
			badge = "✓"
			state_text = "Researched"
		elif is_active:
			state = "active"
			disabled = true
			active_tech_id = tech_id
			progress = _research_active_progress
			var caption: String = SkirmishHudFormat.format_progress_caption(_research_active_progress, _research_active_remaining)
			badge = "%d%%" % int(round(_research_active_progress * 100.0))
			state_text = "Researching — %s" % caption
		elif status == &"available" and _can_afford(cost):
			state_text = "Click to research"
		else:
			dim = true
			if status == &"available":
				state_text = _not_enough_text(cost)
			elif not status_text.is_empty():
				state_text = status_text.trim_suffix(".")
			else:
				state_text = "Locked"
		list_parts.append(String(tech_id))
		tiles.append({
			"id": String(tech_id), "action": &"research", "icon_key": tech_id, "name": display_name,
			"meta": {"tech_id": tech_id},
			"cost": cost, "state": state, "dim": dim, "disabled": disabled, "progress": progress,
			"badge": badge,
			"tooltip": SkirmishHudFormat.format_tile_tooltip(display_name, cost, description, state_text),
			"state_text": state_text, "hint": "",
		})
	if active_tech_id != &"" and _has_world_method(&"get_research_cancel_preview"):
		var cancel_preview_raw: Variant = _world_call(
			&"get_research_cancel_preview", [_local_player_id, active_tech_id]
		)
		if cancel_preview_raw is Dictionary and bool((cancel_preview_raw as Dictionary).get("ok", false)):
			var cancel_preview: Dictionary = cancel_preview_raw as Dictionary
			var raw_refund: Variant = cancel_preview.get("cost", {})
			var refund: Dictionary = _normalize_cost_entries(raw_refund as Dictionary) if raw_refund is Dictionary else {}
			var refund_text: String = SkirmishHudFormat.format_cost(refund)
			var research_name: String = str(cancel_preview.get("name", active_tech_id)).strip_edges()
			if research_name.is_empty():
				research_name = String(active_tech_id)
			list_parts.append("cancel_research")
			tiles.append({
				"id": "cancel_research", "action": &"cancel_research", "icon_key": &"action.close",
				"name": "Cancel Research", "meta": {"tech_id": active_tech_id},
				"cost": {}, "state": "normal", "dim": false, "disabled": false,
				"tooltip": "Cancel research on %s — refund %s." % [research_name, refund_text],
				"state_text": "Refund %s" % refund_text, "hint": "",
			})
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|research|%s" % [str(view.get("context_key", "")), ",".join(list_parts)]
	var building_name: String = str(info.get("name", "Building"))
	view["detail"] = {
		"title": "Research", "cost": {},
		"state": SkirmishHudFormat.first_line("Host: %s" % building_name, 26),
		"hint": "Only this building's technologies appear here",
	}
	if active_tech_id != &"":
		var active_name: String = _research_active_name
		if active_name.is_empty():
			active_name = str((_find_research_entry(active_tech_id) as Dictionary).get("display_name", String(active_tech_id)))
		var caption: String = SkirmishHudFormat.format_progress_caption(_research_active_progress, _research_active_remaining)
		view["status"] = {
			"icon_key": active_tech_id, "progress": _research_active_progress,
			"text": "Researching %s" % caption,
			"tooltip": "Researching %s — %s" % [active_name, caption], "emphasis": true,
		}
	else:
		view["status"] = {
			"icon_key": &"action.research", "progress": -1.0,
			"text": "No active research" if not tiles.is_empty() else "No research here",
			"tooltip": "Start a technology hosted by this building.",
		}
	return view


func _fill_age_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var max_age: bool = _next_age_name.is_empty() or not _age_advance_visible
	var tile_id: String = _age_tile_id()
	var age_name: String = _next_age_name if not _next_age_name.is_empty() else _current_age_name
	var icon_key: StringName = _next_age_id if _next_age_id != &"" and SkirmishHudIcons.is_known_key(_next_age_id) else get_age_icon_key()
	var state: String = "normal"
	var dim: bool = false
	var disabled: bool = false
	var progress: float = -1.0
	var badge: String = ""
	var state_text: String = ""
	if max_age:
		state = "researched"
		disabled = true
		badge = "MAX"
		state_text = "Highest age reached"
	elif _age_advancing:
		state = "active"
		disabled = true
		progress = _age_progress
		badge = "%d%%" % int(round(_age_progress * 100.0))
		state_text = "Advancing — %s" % SkirmishHudFormat.format_progress_caption(_age_progress, _age_remaining)
	elif _age_can_advance:
		state_text = "Click to advance"
	else:
		dim = true
		state_text = _age_block_text if not _age_block_text.is_empty() else "Cannot advance yet"
	var cost: Dictionary = {} if max_age else _age_cost
	var title: String = "Final age: %s" % _current_age_name if max_age else "Advance to %s" % age_name
	var description: String = "%s is the final age" % _current_age_name if max_age else "Leads to the next age with new unlocks."
	var tile: Dictionary = {
		"id": tile_id, "action": &"age", "icon_key": icon_key, "name": age_name,
		"cost": cost, "state": state, "dim": dim, "disabled": disabled, "progress": progress,
		"badge": badge,
		"tooltip": SkirmishHudFormat.format_tile_tooltip(title, cost, description, state_text),
		"state_text": state_text, "hint": "",
	}
	view["mode"] = "grid"
	view["tiles"] = [tile]
	view["list_key"] = "%s|age|%s" % [str(view.get("context_key", "")), tile_id]
	view["detail"] = {
		"title": age_name, "cost": cost,
		"state": SkirmishHudFormat.first_line("Current: %s" % _current_age_name, 26),
		"hint": "Town Center hosts age advance",
	}
	if max_age:
		view["status"] = {
			"icon_key": get_age_icon_key(), "progress": -1.0,
			"text": "Highest age reached", "tooltip": _current_age_name,
		}
	elif _age_advancing:
		var caption: String = SkirmishHudFormat.format_progress_caption(_age_progress, _age_remaining)
		view["status"] = {
			"icon_key": icon_key, "progress": _age_progress,
			"text": "Advancing %s" % caption,
			"tooltip": "Advancing to %s — %s" % [age_name, caption], "emphasis": true,
		}
	elif dim:
		var reason: String = state_text
		view["status"] = {
			"icon_key": &"action.lock", "progress": -1.0,
			"text": SkirmishHudFormat.first_line(reason, 34), "tooltip": reason,
		}
	else:
		view["status"] = {
			"icon_key": icon_key, "progress": -1.0,
			"text": SkirmishHudFormat.first_line("Ready: %s" % age_name, 30),
			"tooltip": "Advance to %s." % age_name, "emphasis": true,
		}
	return view


func _fill_upgrade_tab(view: Dictionary, info: Dictionary) -> Dictionary:
	var entries: Array[Dictionary] = _resolve_upgrade_entries(info)
	if entries.is_empty():
		var fallback_name: String = _upgrade_target_name.strip_edges()
		if not fallback_name.is_empty():
			var fallback_target: StringName = _building_id_for_display_name(fallback_name)
			entries.append({
				"option_id": fallback_target if fallback_target != &"" else fallback_name,
				"target_id": fallback_target, "name": fallback_name,
				"cost": _upgrade_cost.duplicate(true), "time": 0.0,
				"available": _upgrade_reason.is_empty(), "reason": &"",
				"reason_text": _upgrade_reason, "legacy": true,
			})
	var entity_id: int = int(info.get("entity_id", 0))
	if entity_id <= 0:
		entity_id = _upgrade_entity_id
	_upgrade_tile_options.clear()
	var tiles: Array[Dictionary] = []
	var tile_ids: Array[String] = []
	var tile_names: Array[String] = []
	var used_ids: Array[String] = []
	var primary_state_text: String = ""
	var active_state_text: String = ""
	var any_clickable: bool = false
	for index: int in range(entries.size()):
		var option: Dictionary = entries[index].duplicate(true)
		var tile_id: String = "upgrade"
		if index > 0:
			tile_id = _upgrade_option_tile_id(option, index, used_ids)
		used_ids.append(tile_id)
		_upgrade_tile_options[tile_id] = option
		var tile: Dictionary = _build_upgrade_tile(option, tile_id, entity_id)
		if index == 0:
			primary_state_text = str(tile.get("state_text", ""))
		if _upgrade_upgrading and _is_active_upgrade_option(option):
			active_state_text = str(tile.get("state_text", ""))
		if not bool(tile.get("dim", false)) and not bool(tile.get("disabled", false)):
			any_clickable = true
		tile_ids.append(tile_id)
		tile_names.append(str(option.get("name", "Upgrade")))
		tiles.append(tile)
	if (
		_upgrade_upgrading and entity_id > 0
		and _has_world_method(&"get_upgrade_cancel_preview")
	):
		var cancel_raw: Variant = _world_call(
			&"get_upgrade_cancel_preview", [_local_player_id, entity_id]
		)
		if cancel_raw is Dictionary and bool((cancel_raw as Dictionary).get("ok", false)):
			var cancel_preview: Dictionary = cancel_raw as Dictionary
			var raw_refund: Variant = cancel_preview.get("cost", {})
			var refund: Dictionary = _normalize_cost_entries(raw_refund as Dictionary) if raw_refund is Dictionary else {}
			var refund_text: String = SkirmishHudFormat.format_cost(refund)
			var target_label: String = str(cancel_preview.get("target_name", "upgrade")).strip_edges()
			if target_label.is_empty():
				target_label = "upgrade"
			var cancel_upgrade_id: String = "cancel_upgrade"
			tile_ids.append(cancel_upgrade_id)
			tiles.append({
				"id": cancel_upgrade_id, "action": &"cancel_upgrade", "icon_key": &"action.close",
				"name": "Cancel Upgrade", "meta": {"building_entity_id": entity_id},
				"cost": {}, "state": "normal", "dim": false, "disabled": false,
				"tooltip": "Cancel upgrade to %s — refund %s." % [target_label, refund_text],
				"state_text": "Refund %s" % refund_text, "hint": "",
			})
	var primary: Dictionary = entries[0] if not entries.is_empty() else {}
	var primary_name: String = str(primary.get("name", _upgrade_target_name))
	var primary_cost: Dictionary = (primary.get("cost", _upgrade_cost) as Dictionary)
	var primary_target_id: StringName = primary.get("target_id", &"") as StringName
	if primary_target_id == &"":
		primary_target_id = _building_id_for_display_name(primary_name)
	var detail_state: String = primary_state_text
	var status_text: String = primary_state_text
	if tiles.size() > 1:
		if _upgrade_upgrading:
			if not active_state_text.is_empty():
				detail_state = active_state_text
				status_text = active_state_text
		elif any_clickable:
			detail_state = "Choose an upgrade"
			status_text = "Choose an upgrade"
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|upgrade|%s" % [str(view.get("context_key", "")), "|".join(tile_ids)]
	view["detail"] = {
		"title": "Upgrade: %s" % primary_name, "cost": primary_cost,
		"state": detail_state, "hint": "Upgrades this building in place",
	}
	view["status"] = {
		"icon_key": &"action.upgrade",
		"progress": _upgrade_progress if _upgrade_upgrading else -1.0,
		"text": SkirmishHudFormat.first_line(status_text, 36), "tooltip": status_text,
		"emphasis": _upgrade_upgrading,
	}
	return view


func _build_upgrade_tile(option: Dictionary, tile_id: String, entity_id: int) -> Dictionary:
	var target_name: String = str(option.get("name", "Upgrade")).strip_edges()
	if target_name.is_empty():
		target_name = "Upgrade"
	var option_id: StringName = option.get("option_id", &"") as StringName
	var target_id: StringName = option.get("target_id", &"") as StringName
	if target_id == &"":
		target_id = _building_id_for_display_name(target_name)
	var cost: Dictionary = (option.get("cost", {}) as Dictionary).duplicate(true)
	var time_seconds: float = float(option.get("time", 0.0))
	var state: String = "normal"
	var dim: bool = false
	var disabled: bool = false
	var progress: float = -1.0
	var badge: String = ""
	var state_text: String = ""
	if _upgrade_upgrading and _is_active_upgrade_option(option):
		state = "active"
		disabled = true
		progress = _upgrade_progress
		badge = "%d%%" % int(round(_upgrade_progress * 100.0))
		state_text = "Upgrading — %s" % SkirmishHudFormat.format_progress_caption(_upgrade_progress)
	elif _upgrade_upgrading:
		dim = true
		state_text = "Upgrade in progress"
	else:
		if not bool(option.get("available", true)):
			var reason_code: StringName = option.get("reason", &"") as StringName
			var reason_text: String = str(option.get("reason_text", "")).strip_edges()
			if not (reason_code == &"not_enough_resources" and _can_afford(cost)):
				dim = true
				state_text = _upgrade_reason_text(reason_code, reason_text).trim_suffix(".")
				if state_text.is_empty():
					state_text = "Unavailable"
		if state_text.is_empty():
			if not _can_afford(cost):
				dim = true
				state_text = _not_enough_text(cost)
			else:
				state_text = "Click to upgrade"
	var description: String = "Upgrade this building."
	if time_seconds > 0.0:
		description = "Upgrade this building in %ds." % int(ceilf(time_seconds))
	var icon_key: StringName = _upgrade_icon_key(target_id, target_name)
	return {
		"id": tile_id, "action": &"upgrade", "icon_key": icon_key, "name": target_name,
		"building_id": target_id, "target_id": target_id, "option_id": option_id, "time": time_seconds,
		"meta": {
			"building_id": target_id, "building_entity_id": entity_id,
			"target_id": target_id, "option_id": option_id, "upgrade_tile_id": tile_id,
		},
		"cost": cost, "state": state, "dim": dim, "disabled": disabled, "progress": progress,
		"badge": badge,
		"tooltip": SkirmishHudFormat.format_tile_tooltip(
			"Upgrade to %s" % target_name, cost, description, state_text
		),
		"state_text": state_text, "hint": "",
	}


func _resolve_upgrade_entries(info: Dictionary) -> Array[Dictionary]:
	var entity_id: int = int(info.get("entity_id", 0))
	if entity_id <= 0:
		entity_id = _upgrade_entity_id
	if not _upgrade_options.is_empty():
		var entries: Array[Dictionary] = _upgrade_options.duplicate(true)
		var legacy_single: bool = entries.size() == 1 and bool(entries[0].get("legacy", false))
		if legacy_single and _world_has_upgrade_options() and entity_id > 0:
			var live_options: Array[Dictionary] = _fetch_world_upgrade_options(entity_id)
			if not live_options.is_empty():
				return live_options
		return entries
	if _world_has_upgrade_options() and entity_id > 0:
		return _fetch_world_upgrade_options(entity_id)
	return []


func _world_has_upgrade_options() -> bool:
	return _world != null and is_instance_valid(_world) and _world.has_method(&"get_upgrade_options")


func _fetch_world_upgrade_options(entity_id: int) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var raw_options: Variant = _world_call(&"get_upgrade_options", [entity_id, 1])
	if not (raw_options is Array):
		return entries
	for raw: Variant in raw_options as Array:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = _normalize_upgrade_option(raw as Dictionary)
		if not entry.is_empty():
			entries.append(entry)
	return entries


func _upgrade_option_tile_id(option: Dictionary, index: int, used_ids: Array[String]) -> String:
	var key: String = str(option.get("option_id", "")).strip_edges()
	if key.is_empty():
		key = str(option.get("target_id", "")).strip_edges()
	key = key.trim_prefix("building.")
	key = SkirmishCommandMenuTiles.sanitize_id(key)
	if key.is_empty():
		key = str(index)
	var candidate: String = "upgrade:%s" % key
	var suffix: int = 2
	while used_ids.has(candidate) or candidate == "upgrade":
		candidate = "upgrade:%s_%d" % [key, suffix]
		suffix += 1
	return candidate


func _is_active_upgrade_option(option: Dictionary) -> bool:
	if _upgrade_options.is_empty():
		return false
	var target_id: StringName = option.get("target_id", &"") as StringName
	if _upgrade_active_target_id != &"":
		return target_id == _upgrade_active_target_id
	var primary: Dictionary = _upgrade_options[0]
	if target_id != (primary.get("target_id", &"") as StringName):
		return false
	return str(option.get("option_id", "")) == str(primary.get("option_id", ""))


func _lifecycle_block_text(reason: StringName) -> String:
	match reason:
		&"match_over":
			return "Match over"
		&"not_owner":
			return "Not your building"
		&"already_constructed":
			return "Already completed"
		&"not_constructed":
			return "Still under construction"
		&"already_upgrading":
			return "Upgrade in progress"
		&"not_upgrading":
			return "Not upgrading"
		&"empty_queue":
			return "Queue empty"
		&"invalid_index":
			return "Invalid queue slot"
		&"unknown_tech":
			return "Unknown technology"
		&"not_in_progress":
			return "Not being researched"
		&"already_researched":
			return "Already researched"
		&"full_health":
			return "Full health"
		&"repair_in_progress":
			return "Already repairing"
		&"no_worker":
			return "Select a Worker"
		&"not_enough_resources":
			return "Not enough resources"
	return "Unavailable"


func _upgrade_reason_text(reason_code: StringName, fallback_text: String = "") -> String:
	if reason_code == &"not_constructed":
		return "Finish construction first"
	if reason_code == &"not_enough_resources":
		return "Not enough resources"
	if reason_code == &"":
		return fallback_text
	var described: String = SkirmishHudFormat.describe_reason(reason_code)
	if described.begins_with("Order rejected"):
		if not fallback_text.is_empty():
			return fallback_text
		return String(reason_code).capitalize().replace("_", " ")
	if not fallback_text.is_empty() and described == "OK":
		return fallback_text
	return described


func _upgrade_icon_key(target_id: StringName, target_name: String) -> StringName:
	if target_id != &"" and SkirmishHudIcons.is_known_key(target_id):
		return target_id
	var lowered: String = target_name.to_lower()
	if lowered.contains("gate"):
		return &"action.upgrade_gate"
	if lowered.contains("tower") or lowered.contains("bastion"):
		return &"action.upgrade_tower"
	return &"action.upgrade"


func _fill_multi_view(view: Dictionary) -> Dictionary:
	var tabs: Array[Dictionary] = [
		_make_tab(&"units", &"action.focus", "Units"),
		_make_tab(&"orders", &"action.stop", "Orders"),
	]
	var tab: StringName = _active_tab if _active_tab == &"orders" else &"units"
	view["tabs"] = tabs
	view["active_tab"] = tab
	if tab == &"orders":
		return _fill_multi_orders_tab(view)
	var tiles: Array[Dictionary] = []
	var list_parts: Array[String] = []
	var max_tiles: int = 16
	var chip_type_count: int = _selection_chips.size()
	var total_units: int = 0
	for index: int in range(chip_type_count):
		var raw_chip: Variant = _selection_chips[index]
		var chip: Dictionary = raw_chip as Dictionary if raw_chip is Dictionary else {}
		var unit_id: StringName = StringName(str(chip.get("unit_id", &"")))
		var label: String = str(chip.get("label", _unit_display_name(unit_id))).strip_edges()
		var count: int = maxi(int(chip.get("count", 1)), 1)
		total_units += count
		var icon_key: StringName = StringName(str(chip.get("icon_key", unit_id)))
		var tile_id: String = "multi:%d" % index
		var badge: String = "×%d" % count if count > 1 else ""
		var state_text: String = "%s ×%d" % [label, count] if count > 1 else label
		var team_glyph: String = AccessibilityPalette.team_glyph(1)
		if not team_glyph.is_empty():
			state_text = "%s %s" % [team_glyph, state_text]
		list_parts.append("%s:%d" % [String(unit_id), count])
		tiles.append({
			"id": tile_id, "action": &"", "icon_key": icon_key, "name": label,
			"meta": {"unit_id": unit_id, "count": count},
			"cost": {}, "state": "selected", "dim": false, "disabled": true,
			"badge": badge, "tooltip": "%s (%s)" % [state_text, "in selection"],
			"state_text": state_text, "hint": "", "text": state_text,
			"cue_color": AccessibilityPalette.team_color(1),
		})
	var overflow: int = maxi(_selection_overflow, maxi(total_units - max_tiles, 0))
	if overflow > 0:
		list_parts.append("overflow:%d" % overflow)
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|multi|%s|%d" % [str(view.get("context_key", "")), ",".join(list_parts), overflow]
	var count_text: String = "%d selected" % total_units
	if overflow > 0:
		count_text = "%d selected (+%d more)" % [total_units, overflow]
	view["detail"] = {
		"title": "Selection", "cost": {}, "state": count_text,
		"hint": _detail_hint("Right-click to order the whole group"),
	}
	var status_line: String = str(_selection_ctx.get("status", _selection_status)).strip_edges()
	if status_line.is_empty():
		status_line = count_text
	view["status"] = {
		"icon_key": &"action.focus", "progress": -1.0,
		"text": SkirmishHudFormat.first_line(status_line, 64),
		"tooltip": str(_selection_ctx.get("status_tooltip", status_line)),
	}
	return view


## Orders tab for own multi-unit selections: attack-move, patrol, stop and the
## four command formations. Tiles emit intent signals only.
func _fill_multi_orders_tab(view: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	var tile_ids: Array[String] = []
	tiles.append({
		"id": "order:attack_move", "action": &"order_mode", "icon_key": &"stance.aggressive",
		"name": "Attack-move", "meta": {"mode": &"attack_move"}, "cost": {},
		"state": "normal", "dim": false, "disabled": false, "badge": "R",
		"tooltip": "Attack-move (R): advance in formation and engage enemies on the way. Hold Shift to queue.",
		"state_text": "R — left-click ground", "hint": "Shift queues",
	})
	tile_ids.append("order:attack_move")
	tiles.append({
		"id": "order:patrol", "action": &"order_mode", "icon_key": &"stance.patrol",
		"name": "Patrol", "meta": {"mode": &"patrol"}, "cost": {},
		"state": "normal", "dim": false, "disabled": false, "badge": "P",
		"tooltip": "Patrol (P): alternate between here and a target point, engaging enemies on the way. Hold Shift to queue.",
		"state_text": "P — left-click ground", "hint": "Shift queues",
	})
	tile_ids.append("order:patrol")
	tiles.append({
		"id": "order:stop", "action": &"order_stop", "icon_key": &"action.stop",
		"name": "Stop", "meta": {}, "cost": {},
		"state": "normal", "dim": false, "disabled": false, "badge": "X",
		"tooltip": "Stop (X): halt the current order and clear queued orders.",
		"state_text": "X — clear current + queue", "hint": "",
	})
	tile_ids.append("order:stop")
	for formation: StringName in FormationRules.get_command_formation_ids():
		var display_name: String = FormationRules.get_display_name(formation)
		var active: bool = _current_formation == formation
		var tile_id: String = "formation:%s" % String(formation)
		tile_ids.append(tile_id)
		tiles.append({
			"id": tile_id, "action": &"formation", "icon_key": &"stance.defend",
			"name": display_name, "meta": {"formation": formation}, "cost": {},
			"state": "selected" if active else "normal", "dim": false, "disabled": false,
			"badge": "●" if active else "",
			"tooltip": "Set group formation: %s. Applies to the next move, attack-move and patrol orders." % display_name,
			"state_text": "Active formation" if active else "Click to set formation", "hint": "",
		})
	var formation_label: String = (
		FormationRules.get_display_name(_current_formation) if _current_formation != &"" else "Default"
	)
	var stance_ctx: Dictionary = _stance_context()
	var stance_supported: bool = bool(stance_ctx.get("supported", false))
	var stance_id: StringName = stance_ctx.get("stance", &"") as StringName
	var stance_hint: String = ""
	if stance_supported:
		var cycle_key: String = get_stance_cycle_key()
		for stance_tile: Dictionary in SkirmishStanceUi.build_stance_tiles(
			stance_id, cycle_key, not cycle_key.is_empty()
		):
			tiles.append(stance_tile)
			tile_ids.append(str(stance_tile.get("id", "")))
		if not cycle_key.is_empty():
			stance_hint = "%s cycles stance" % cycle_key
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|orders|%s|%s|%s" % [
		str(view.get("context_key", "")), ",".join(tile_ids), String(_current_formation),
		String(stance_id),
	]
	var orders_hint: String = "R attack-move · P patrol · Shift queues · X stop"
	if not stance_hint.is_empty():
		orders_hint = "%s · %s" % [orders_hint, stance_hint]
	orders_hint = _detail_hint(orders_hint)
	var state_text: String = "Formation: %s" % formation_label
	if stance_supported:
		state_text = "%s  ·  %s" % [state_text, SkirmishStanceUi.format_stance_caption(stance_id)]
	view["detail"] = {
		"title": "Orders", "cost": {},
		"state": state_text,
		"hint": orders_hint,
	}
	view["status"] = {
		"icon_key": &"action.stop", "progress": -1.0,
		"text": "Orders — formation %s" % formation_label,
		"tooltip": "Attack-move/patrol enter a cursor mode: left-click ground to issue, right-click or Esc cancels. Shift appends to the unit's order queue. Stance tiles set Aggressive/Defend/Patrol for the selected military units.",
	}
	return view


## Body rows for an identity card: every status line after the first, since
## the identity header already shows the first line (tooltip has the full text).
func _card_body_lines(raw_status: String, fallback: String) -> Array[String]:
	var lines: Array[String] = []
	for raw_line: String in raw_status.split("\n"):
		var line: String = raw_line.strip_edges()
		if not line.is_empty():
			lines.append(line)
	if lines.is_empty():
		lines.append(fallback)
	if lines.size() > 1:
		lines.remove_at(0)
	return lines


func _hero_skills_supported() -> bool:
	return _world != null and is_instance_valid(_world) and _world.has_method(&"get_hero_skills")


## Selected entity id when the selection holds exactly one own living nation
## hero (the world's hero for the local player); 0 otherwise.
func _selection_hero_entity_id() -> int:
	if not _hero_skills_supported():
		return 0
	var ctx: Dictionary = _selection_ctx
	if ctx.is_empty():
		return 0
	if str(ctx.get("kind", "")) != "unit" or str(ctx.get("owner", "")) != "own":
		return 0
	if bool(ctx.get("has_own_worker", false)):
		return 0
	var selected_id: int = int(ctx.get("entity_id", 0))
	if selected_id <= 0:
		return 0
	var hero_raw: Variant = _world_call(&"get_hero_unit", [_local_player_id])
	if hero_raw == null or not (hero_raw is Object) or not is_instance_valid(hero_raw as Object):
		return 0
	if int((hero_raw as Object).get("entity_id")) != selected_id:
		return 0
	return selected_id


func _is_own_hero_selected() -> bool:
	return _selection_hero_entity_id() > 0


func _hero_skill_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var raw: Variant = _world_call(&"get_hero_skills", [_local_player_id])
	if raw is Array:
		for entry: Variant in raw as Array:
			if entry is Dictionary:
				entries.append((entry as Dictionary).duplicate(true))
	return entries


func _hero_mounted() -> bool:
	var raw: Variant = _world_call(&"is_hero_mounted", [_local_player_id])
	return raw is bool and bool(raw)


func _hero_skill_signature(entries: Array[Dictionary], mounted: bool) -> String:
	var parts: Array[String] = []
	for entry: Dictionary in entries:
		parts.append("%s|%s|%s|%s|%s" % [
			str(entry.get("ability_id", &"")),
			"1" if bool(entry.get("ready", false)) else "0",
			str(maxi(1, int(ceilf(float(entry.get("cooldown_remaining", 0.0)))))),
			str(entry.get("reason", &"")),
			str(entry.get("display_name", "")),
		])
	parts.append("mounted:1" if mounted else "mounted:0")
	return ";".join(parts)


func _hero_tabs() -> Array[Dictionary]:
	var tabs: Array[Dictionary] = [_make_tab(&"hero", &"action.hero", "Hero")]
	if _controls_visible:
		tabs.append(_make_tab(&"controls", &"action.help", "Controls"))
	return tabs


func _fill_hero_view(view: Dictionary) -> Dictionary:
	var skills: Array[Dictionary] = _hero_skill_entries()
	if skills.is_empty():
		return _fill_card_view(view)
	var tabs: Array[Dictionary] = _hero_tabs()
	var ids: Array[StringName] = _tab_ids(tabs)
	var tab: StringName = _active_tab
	if not ids.has(tab) or (tab == &"controls" and not _controls_visible):
		tab = &"hero"
	view["tabs"] = tabs
	view["active_tab"] = tab
	view["context_key"] = _context_key_for(&"hero")
	if tab == &"controls":
		return _fill_controls_view(view)
	return _fill_hero_skills_tab(view, skills)


func _build_hero_skill_tile(entry: Dictionary, mounted: bool) -> Dictionary:
	var ability_id: StringName = StringName(str(entry.get("ability_id", &"")))
	var display_name: String = str(entry.get("display_name", "")).strip_edges()
	if display_name.is_empty():
		display_name = String(ability_id)
	var description: String = str(entry.get("description", "")).strip_edges()
	var kind: String = str(entry.get("kind", "active"))
	var cooldown: float = maxf(float(entry.get("cooldown", 0.0)), 0.0)
	var remaining: float = maxf(float(entry.get("cooldown_remaining", 0.0)), 0.0)
	var ready: bool = bool(entry.get("ready", false))
	var reason: StringName = StringName(str(entry.get("reason", &"")))
	var icon_raw: StringName = StringName(str(entry.get("icon_key", &"")))
	var icon_key: StringName = icon_raw if icon_raw != &"" else ability_id
	var is_warhorse: bool = ability_id == &"ability.warhorse" or kind == "toggle"
	var tile_id: String = "hero_skill:%s" % String(ability_id)
	var tile_name: String = "Dismount" if (is_warhorse and mounted) else display_name
	var dim: bool = false
	var disabled: bool = false
	var badge: String = ""
	var state_text: String = ""
	if remaining > 0.0:
		var seconds: int = maxi(1, int(ceilf(remaining)))
		dim = true
		disabled = true
		badge = "%ds" % seconds
		state_text = "On cooldown — %ds" % seconds
	elif not ready:
		dim = true
		disabled = true
		state_text = SkirmishHudFormat.describe_reason(reason).trim_suffix(".")
		if state_text.is_empty():
			state_text = "Unavailable"
	elif is_warhorse:
		state_text = "Mounted — click to dismount" if mounted else "Click to ride"
	else:
		state_text = "Ready"
	var tip_lines: Array[String] = [display_name]
	if not description.is_empty():
		tip_lines.append(description)
	if cooldown > 0.0:
		tip_lines.append("Cooldown: %ds" % maxi(1, int(ceilf(cooldown))))
	if not state_text.is_empty():
		tip_lines.append(state_text)
	return {
		"id": tile_id, "action": &"hero_skill", "icon_key": icon_key, "name": tile_name,
		"ability_id": ability_id, "cost": {}, "state": "normal",
		"dim": dim, "disabled": disabled, "progress": -1.0, "badge": badge,
		"meta": {"ability_id": ability_id, "tile_id": tile_id},
		"tooltip": "\n".join(tip_lines), "state_text": state_text, "hint": "",
	}


func _fill_hero_skills_tab(view: Dictionary, skills: Array[Dictionary]) -> Dictionary:
	var mounted: bool = _hero_mounted()
	var tiles: Array[Dictionary] = []
	var tile_ids: Array[String] = []
	var ready_count: int = 0
	for entry: Dictionary in skills:
		var tile: Dictionary = _build_hero_skill_tile(entry, mounted)
		if bool(entry.get("ready", false)):
			ready_count += 1
		tiles.append(tile)
		tile_ids.append(str(tile.get("id", "")))
	var summary: String = "%d/%d usable now" % [ready_count, skills.size()]
	if mounted:
		summary += " · Mounted"
	var ctx: Dictionary = _selection_ctx
	var rpg_compact: String = str(ctx.get("hero_rpg_compact", "")).strip_edges()
	var relic_text: String = str(ctx.get("hero_relic_text", "")).strip_edges()
	var rpg_text: String = str(ctx.get("hero_rpg_text", "")).strip_edges()
	var hint_text: String = "Nation hero abilities"
	var status_text: String = summary
	var status_tooltip: String = summary
	if not rpg_compact.is_empty():
		status_text = "%s · %s" % [summary, rpg_compact]
		status_tooltip = status_text
		hint_text = rpg_compact
		if not relic_text.is_empty():
			hint_text = "%s\n%s" % [rpg_compact, relic_text]
			status_tooltip = "%s\n%s" % [status_text, relic_text]
		if not rpg_text.is_empty():
			hint_text = rpg_text
			status_tooltip = "%s\n%s" % [status_text, rpg_text]
	_hero_skill_refresh_signature = _hero_skill_signature(skills, mounted)
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|hero_skills|%s|%s" % [
		str(view.get("context_key", "")), "|".join(tile_ids),
		"mounted" if mounted else "foot",
	]
	view["detail"] = {
		"title": "Hero Skills", "cost": {}, "state": summary,
		"hint": hint_text,
	}
	view["status"] = {
		"icon_key": &"action.hero", "progress": -1.0,
		"text": SkirmishHudFormat.first_line(status_text, 36),
		"tooltip": status_tooltip,
		"emphasis": ready_count > 0,
	}
	return view


func _refresh_hero_skill_tiles_if_changed() -> void:
	if not is_node_ready() or not is_instance_valid(_command_menu):
		return
	if not _is_own_hero_selected():
		_hero_skill_refresh_signature = ""
		return
	var entries: Array[Dictionary] = _hero_skill_entries()
	var mounted: bool = _hero_mounted()
	var signature: String = _hero_skill_signature(entries, mounted)
	if signature == _hero_skill_refresh_signature:
		return
	_hero_skill_refresh_signature = signature
	_on_menu_dirty()


## "Inside: 2 × Militia, 1 × Archer" manifest for ship cargo.
func _ship_cargo_manifest_text(ship_entity_id: int) -> String:
	if ship_entity_id <= 0 or not _has_world_method(&"get_ship_cargo"):
		return ""
	var raw: Variant = _world_call(&"get_ship_cargo", [ship_entity_id])
	if not (raw is Array):
		return ""
	var counts: Dictionary = {}
	var order: Array[StringName] = []
	for entry: Variant in raw as Array:
		if not (entry is Dictionary):
			continue
		var unit_id: StringName = StringName(str((entry as Dictionary).get("unit_id", &"")))
		if unit_id == &"":
			continue
		if not counts.has(unit_id):
			counts[unit_id] = 0
			order.append(unit_id)
		counts[unit_id] = int(counts[unit_id]) + 1
	if order.is_empty():
		return ""
	var parts: Array[String] = []
	for unit_id: StringName in order:
		parts.append("%d × %s" % [int(counts[unit_id]), _unit_display_name(unit_id)])
	return "Inside: %s" % ", ".join(parts)


func _garrison_occupant_rows(entity_id: int) -> Array[Dictionary]:
	if entity_id <= 0 or not _has_world_method(&"get_garrison_occupants"):
		return []
	var raw: Variant = _world_call(&"get_garrison_occupants", [entity_id])
	if not (raw is Array):
		return []
	var counts: Dictionary = {}
	var order: Array[StringName] = []
	for entry: Variant in raw as Array:
		if not (entry is Dictionary):
			continue
		var unit_id: StringName = StringName(str((entry as Dictionary).get("unit_id", &"")))
		if unit_id == &"":
			continue
		if not counts.has(unit_id):
			counts[unit_id] = 0
			order.append(unit_id)
		counts[unit_id] = int(counts[unit_id]) + 1
	var rows: Array[Dictionary] = []
	for unit_id: StringName in order:
		rows.append({"unit_id": unit_id, "name": _unit_display_name(unit_id), "count": int(counts[unit_id])})
	return rows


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
	var rows: Array[Dictionary] = _garrison_occupant_rows(building_entity_id)
	var parts: Array[String] = []
	for row: Dictionary in rows:
		parts.append("%d × %s" % [int(row.get("count", 1)), str(row.get("name", "Unit"))])
	return ", ".join(parts)


func _fill_card_view(view: Dictionary) -> Dictionary:
	var ctx: Dictionary = _selection_ctx
	var icon_key: StringName = StringName(str(ctx.get("icon_key", &"")))
	if bool(_stance_context().get("supported", false)):
		var tabs: Array[Dictionary] = [
			_make_tab(&"info", icon_key if icon_key != &"" else &"action.focus", "Info"),
			_make_tab(&"orders", &"action.stop", "Orders"),
		]
		var tab: StringName = _active_tab if _active_tab == &"orders" else &"info"
		view["tabs"] = tabs
		view["active_tab"] = tab
		if tab == &"orders":
			return _fill_stance_tab(view)
	var raw_status: String = str(ctx.get("status", _selection_status))
	var lines: Array[String] = _card_body_lines(raw_status, _selection_title)
	var rows: Array[Dictionary] = []
	# Own ship carrying passengers: show an AoE-style cargo manifest and an
	# explicit "Unload All" action tile.
	var selected_entity_id: int = int(ctx.get("entity_id", 0))
	var cargo_count: int = 0
	if (
		str(ctx.get("kind", "")) == "unit" and str(ctx.get("owner", "")) == "own"
		and selected_entity_id > 0 and _has_world_method(&"get_ship_transport_capacity")
		and _has_world_method(&"get_ship_passenger_count")
	):
		var capacity_check: int = int(_world_call(&"get_ship_transport_capacity", [selected_entity_id]))
		if capacity_check > 0:
			cargo_count = int(_world_call(&"get_ship_passenger_count", [selected_entity_id]))
			if cargo_count > 0:
				var manifest_text: String = _ship_cargo_manifest_text(selected_entity_id)
				rows.append({
					"id": "cargo_manifest", "action": &"",
					"icon_key": icon_key if icon_key != &"" else &"action.focus",
					"text": manifest_text if not manifest_text.is_empty() else "Inside: %d unit(s)" % cargo_count,
					"tooltip": "Units currently aboard this ship (%d)." % cargo_count,
					"key_text": "", "state": "normal", "dim": false, "disabled": true,
				})
				if _has_world_method(&"request_ship_unload"):
					rows.append({
						"id": "unload_ship:%d" % selected_entity_id, "action": &"unload_ship",
						"icon_key": icon_key if icon_key != &"" else &"action.focus",
						"name": "Unload All", "meta": {"ship_entity_id": selected_entity_id},
						"text": "Unload All (%d)" % cargo_count,
						"tooltip": "Unload every passenger at the nearest safe shore, dock or ford.",
						"key_text": "", "state": "normal", "dim": false, "disabled": false,
					})
	# Context-cursor hints (transport embark/land/full) are list rows in card
	# mode because the detail panel is hidden for list views.
	var max_body: int = 4
	if not _context_hint_text.is_empty():
		max_body = 3
		rows.append({
			"id": "context_hint", "action": &"",
			"icon_key": icon_key if icon_key != &"" else &"action.focus",
			"text": _context_hint_text, "tooltip": _context_hint_text, "key_text": "",
			"state": "normal", "dim": false, "disabled": false,
			"text_color": Color(0.98, 0.89, 0.62, 1.0),
		})
	for index: int in range(mini(lines.size(), max_body)):
		rows.append({
			"id": "info:%d" % index, "action": &"",
			"icon_key": icon_key if icon_key != &"" else &"action.help",
			"text": lines[index], "tooltip": lines[index], "key_text": "",
			"state": "normal", "dim": false, "disabled": false,
		})
	view["mode"] = "list"
	view["tiles"] = rows
	view["list_key"] = "%s|card|%s|%s|%d" % [str(view.get("context_key", "")), "|".join(lines), _context_hint_text, cargo_count]
	view["detail"] = {}
	view["status"] = {"icon_key": &"", "progress": -1.0, "text": "", "tooltip": raw_status}
	return view


## Orders tab for a single own military unit: only the stance tiles the
## authoritative world can actually store (hidden otherwise).
func _fill_stance_tab(view: Dictionary) -> Dictionary:
	var stance_ctx: Dictionary = _stance_context()
	var current: StringName = stance_ctx.get("stance", &"") as StringName
	var cycle_key: String = get_stance_cycle_key()
	var tiles: Array[Dictionary] = SkirmishStanceUi.build_stance_tiles(
		current, cycle_key, not cycle_key.is_empty()
	)
	var tile_ids: Array[String] = []
	for tile: Dictionary in tiles:
		tile_ids.append(str(tile.get("id", "")))
	view["mode"] = "grid"
	view["tiles"] = tiles
	view["list_key"] = "%s|stances|%s|%s" % [
		str(view.get("context_key", "")), ",".join(tile_ids), String(current),
	]
	var hint: String = "Applies to the selected military unit"
	if not cycle_key.is_empty():
		hint = "%s cycles stance  ·  %s" % [cycle_key, hint]
	hint = _detail_hint(hint)
	view["detail"] = {
		"title": "Stance", "cost": {},
		"state": SkirmishStanceUi.format_stance_caption(current),
		"hint": hint,
	}
	view["status"] = {
		"icon_key": &"action.stop", "progress": -1.0,
		"text": SkirmishStanceUi.format_stance_caption(current),
		"tooltip": "Combat stance controls auto-attack acquisition, chase leash and patrol. Units always auto-retaliate when attacked; explicit orders take priority while active.",
	}
	return view


func _fill_log_view(view: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	var parts: Array[String] = []
	var display_index: int = 0
	for index: int in range(_combat_log_entry_texts.size() - 1, -1, -1):
		var text: String = SkirmishHudFormat.first_line(_combat_log_entry_texts[index], 48)
		var category: StringName = _combat_log_entry_categories[index]
		var icon_key: StringName = StringName(str(COMBAT_LOG_CATEGORY_ICONS.get(category, &"action.log")))
		var color: Color = COMBAT_LOG_CATEGORY_COLORS.get(category, Color(0.85, 0.87, 0.90, 1.0)) as Color
		parts.append(text)
		tiles.append({
			"id": "log:%d" % display_index, "action": &"", "icon_key": icon_key,
			"text": text, "tooltip": text, "key_text": "",
			"state": "normal", "dim": false, "disabled": false,
			"text_color": color,
		})
		display_index += 1
	view["mode"] = "list"
	view["tiles"] = tiles
	view["list_key"] = "%s|log|%d|%s" % [
		str(view.get("context_key", "")), tiles.size(), "|".join(parts),
	]
	view["detail"] = {}
	view["status"] = {
		"icon_key": &"action.log", "progress": -1.0,
		"text": "%d entries (newest first)" % tiles.size() if not tiles.is_empty() else "No combat log entries yet",
		"tooltip": "Combat log — click the log button again or press Esc to close.",
	}
	return view


func _fill_controls_view(view: Dictionary) -> Dictionary:
	var tiles: Array[Dictionary] = []
	var keys: Array[String] = []
	for index: int in range(CONTROLS_HELP_ROWS.size()):
		var row: Dictionary = CONTROLS_HELP_ROWS[index]
		keys.append(str(row.get("key", "")))
		tiles.append({
			"id": "help:%d" % index, "action": &"",
			"icon_key": StringName(str(row.get("icon", &"action.help"))),
			"text": str(row.get("text", "")),
			"tooltip": str(row.get("tooltip", row.get("text", ""))),
			"key_text": str(row.get("key", "")),
			"state": "normal", "dim": false, "disabled": false,
		})
	view["mode"] = "list"
	view["tiles"] = tiles
	view["list_key"] = "%s|controls|%s" % [str(view.get("context_key", "")), ",".join(keys)]
	view["detail"] = {}
	view["status"] = {
		"icon_key": &"action.help", "progress": -1.0,
		"text": "Controls help", "tooltip": "Controls and shortcuts. Toggle via the ? button.",
	}
	return view


# --- Menu interaction handlers -----------------------------------------------

func _on_menu_tile_pressed(action: StringName, tile_id: String) -> void:
	match action:
		&"build":
			build_button_pressed.emit(StringName(tile_id))
		&"train":
			train_button_pressed.emit(StringName(tile_id))
		&"drill":
			var parts: PackedStringArray = tile_id.split(":")
			if parts.size() >= 3:
				drill_button_pressed.emit(int(parts[1]), StringName(parts[2]))
		&"specialize":
			var spec_id: String = tile_id.trim_prefix("spec:")
			specialize_button_pressed.emit(StringName(spec_id))
		&"research":
			research_requested.emit(StringName(tile_id))
		&"age":
			age_advance_requested.emit()
		&"recall_hero":
			hero_recall_requested.emit()
		&"garrison_alarm":
			var garrison_tile: Dictionary = get_tile_data(tile_id)
			var garrison_meta: Dictionary = garrison_tile.get("meta", {}) as Dictionary
			var host_id: int = int(garrison_meta.get("host_entity_id", 0))
			var host_ids: Array[int] = []
			if host_id > 0:
				host_ids.append(host_id)
			garrison_alarm_requested.emit(host_ids)
		&"hero_skill":
			var ability_id: StringName = get_hero_skill_tile_ability_id(tile_id)
			if ability_id != &"":
				hero_skill_requested.emit(ability_id)
		&"order_mode":
			var order_tile: Dictionary = get_tile_data(tile_id)
			var order_meta: Dictionary = order_tile.get("meta", {}) as Dictionary
			var mode: StringName = order_meta.get("mode", &"") as StringName
			if mode != &"":
				order_mode_requested.emit(mode)
		&"order_stop":
			order_stop_requested.emit()
		&"formation":
			var formation_tile: Dictionary = get_tile_data(tile_id)
			var formation_meta: Dictionary = formation_tile.get("meta", {}) as Dictionary
			var formation: StringName = formation_meta.get("formation", &"") as StringName
			if formation != &"":
				formation_selected.emit(formation)
		&"stance":
			var stance_tile: Dictionary = get_tile_data(tile_id)
			var stance_meta: Dictionary = stance_tile.get("meta", {}) as Dictionary
			var stance: StringName = stance_meta.get("stance", &"") as StringName
			if CombatStance.is_valid(stance):
				stance_selected.emit(stance)
		&"upgrade":
			if _upgrade_entity_id > 0:
				var option: Dictionary = _upgrade_tile_options.get(tile_id, {}) as Dictionary
				var target_id: StringName = option.get("target_id", &"") as StringName
				if target_id == &"" and tile_id == "upgrade":
					var primary: Dictionary = _upgrade_tile_options.get("upgrade", {}) as Dictionary
					target_id = primary.get("target_id", &"") as StringName
				upgrade_requested.emit(_upgrade_entity_id)
				upgrade_option_requested.emit(_upgrade_entity_id, target_id)
		&"unload_ship":
			var unload_tile: Dictionary = get_tile_data(tile_id)
			var unload_meta: Dictionary = unload_tile.get("meta", {}) as Dictionary
			var unload_ship_id: int = int(unload_meta.get("ship_entity_id", _selection_ctx.get("entity_id", 0)))
			if unload_ship_id > 0:
				ship_unload_requested.emit(unload_ship_id)
		&"release_garrison":
			var release_tile: Dictionary = get_tile_data(tile_id)
			var release_meta: Dictionary = release_tile.get("meta", {}) as Dictionary
			var release_host_id: int = int(release_meta.get("host_entity_id", _selection_ctx.get("building_entity_id", 0)))
			if release_host_id > 0:
				garrison_release_requested.emit(release_host_id)
		&"cancel_construction":
			var cancel_tile: Dictionary = get_tile_data(tile_id)
			var cancel_meta: Dictionary = cancel_tile.get("meta", {}) as Dictionary
			var cancel_entity_id: int = int(cancel_meta.get("building_entity_id", _selection_ctx.get("building_entity_id", 0)))
			if cancel_entity_id > 0:
				cancel_construction_requested.emit(cancel_entity_id)
		&"cancel_production":
			var prod_tile: Dictionary = get_tile_data(tile_id)
			var prod_meta: Dictionary = prod_tile.get("meta", {}) as Dictionary
			var prod_entity_id: int = int(prod_meta.get("building_entity_id", _selection_ctx.get("building_entity_id", 0)))
			if prod_entity_id > 0:
				cancel_production_requested.emit(prod_entity_id, int(prod_meta.get("index", -1)))
		&"cancel_research":
			var research_tile: Dictionary = get_tile_data(tile_id)
			var research_meta: Dictionary = research_tile.get("meta", {}) as Dictionary
			var cancel_tech_id: StringName = StringName(str(research_meta.get("tech_id", _research_active_id)))
			if cancel_tech_id != &"":
				cancel_research_requested.emit(cancel_tech_id)
		&"cancel_upgrade":
			var upgrade_tile: Dictionary = get_tile_data(tile_id)
			var upgrade_meta: Dictionary = upgrade_tile.get("meta", {}) as Dictionary
			var cancel_upgrade_entity_id: int = int(upgrade_meta.get("building_entity_id", _upgrade_entity_id))
			if cancel_upgrade_entity_id > 0:
				cancel_upgrade_requested.emit(cancel_upgrade_entity_id)
		&"repair":
			var repair_tile: Dictionary = get_tile_data(tile_id)
			var repair_meta: Dictionary = repair_tile.get("meta", {}) as Dictionary
			var repair_entity_id: int = int(repair_meta.get("building_entity_id", 0))
			if repair_entity_id > 0:
				repair_requested.emit(repair_entity_id)


func _on_menu_tab_selected(tab_id: StringName) -> void:
	if tab_id == &"":
		return
	_active_tab = tab_id
	_on_menu_dirty()


# --- Buildable roster / tile construction ------------------------------------

func _resolve_buildable_ids() -> Array[StringName]:
	var raw: Variant = _world_call(&"get_buildable_building_ids_for_player", [1])
	if raw is Array and not (raw as Array).is_empty():
		var ids: Array[StringName] = []
		for entry: Variant in raw as Array:
			var building_id: StringName = StringName(str(entry))
			if building_id != &"":
				ids.append(building_id)
		return ids
	var fallback: Array[StringName] = []
	for building_id: StringName in SkirmishHudFormat.BUILDING_ORDER:
		if _bool_world_call(&"is_building_unlocked", [1, building_id], true):
			fallback.append(building_id)
	return fallback


func _make_build_tile(building_id: StringName) -> Dictionary:
	var definition: Variant = _lookup_definition(&"get_building_definition", building_id)
	var display_name: String = _building_display_name(building_id)
	var cost: Dictionary = _definition_cost(definition)
	var description: String = _definition_text(definition, "description")
	var role_summary: String = _building_role_summary(building_id)
	var selected: bool = _build_mode_id == building_id
	var block: String = _build_block_text(building_id, cost)
	var state: String = "selected" if selected else "normal"
	var dim: bool = not block.is_empty() and not selected
	var state_text: String = block if not block.is_empty() else ("Placing — click to cancel" if selected else "Click to place")
	var hint: String = role_summary
	if selected and not _build_hint_text.is_empty():
		hint = _build_hint_text
	var tooltip_description: String = description
	if not role_summary.is_empty():
		tooltip_description = "%s\n%s" % [description, role_summary] if not description.is_empty() else role_summary
	return {
		"id": String(building_id), "action": &"build", "icon_key": building_id, "name": display_name,
		"building_id": building_id,
		"meta": {"building_id": building_id},
		"cost": cost, "state": state, "dim": dim, "disabled": false,
		"badge": "●" if selected else "",
		"tooltip": SkirmishHudFormat.format_tile_tooltip(display_name, cost, tooltip_description, state_text),
		"state_text": state_text, "hint": hint,
	}


## Short block reason for a build tile, or empty when it can be placed now.
## Prefers the authoritative world gate `can_build_building`; falls back to
## age/unlock + affordability checks while the world helper is absent.
func _build_block_text(building_id: StringName, cost: Dictionary) -> String:
	if not _bool_world_call(&"is_building_unlocked", [1, building_id], true):
		return _unlock_block_text(building_id)
	var gate: Variant = _world_call(&"can_build_building", [1, building_id, true])
	if gate is Dictionary:
		var gate_dict: Dictionary = gate as Dictionary
		if bool(gate_dict.get("ok", true)):
			# World gate accepted (prereqs/age/nation/cost); keep the local
			# affordability guard so HUD totals stay consistent.
			if not _can_afford(cost):
				return _not_enough_text(cost)
			return ""
		var reason: StringName = StringName(str(gate_dict.get("reason", &"")))
		match reason:
			&"missing_prerequisite":
				var missing_text: String = _missing_prerequisite_text(gate_dict.get("missing_prerequisites", []))
				if not missing_text.is_empty():
					return missing_text
				return "Prerequisites not met"
			&"not_enough_resources":
				return _not_enough_text(cost)
			&"age_locked", &"nation_locked":
				return _unlock_block_text(building_id)
			&"unknown_building", &"not_buildable":
				return "Unavailable"
			&"match_over":
				return "Match over"
	if not _has_world_method(&"can_build_building"):
		var fallback_missing: Array[StringName] = _fallback_missing_prerequisites(building_id)
		if not fallback_missing.is_empty():
			return _missing_prerequisite_text(fallback_missing)
	if not _can_afford(cost):
		return _not_enough_text(cost)
	return ""


## Fallback prerequisite check used until the world exposes can_build_building:
## every prerequisite must be owned, alive and fully constructed.
func _fallback_missing_prerequisites(building_id: StringName) -> Array[StringName]:
	var definition: Variant = _lookup_definition(&"get_building_definition", building_id)
	if definition == null:
		return []
	var raw_prereqs: Variant = _def_get(definition, "prerequisite_buildings", [])
	if not (raw_prereqs is Array) or (raw_prereqs as Array).is_empty():
		return []
	var completed: Dictionary = {}
	var raw_buildings: Variant = _world_call(&"get_buildings", [1])
	if raw_buildings is Array:
		for building: Variant in raw_buildings as Array:
			if building == null or typeof(building) != TYPE_OBJECT or not is_instance_valid(building):
				continue
			if building.has_method("is_alive") and not bool(building.call("is_alive")):
				continue
			if building.has_method("is_constructed") and not bool(building.call("is_constructed")):
				continue
			var building_def: Variant = building.call("get_definition") if building.has_method("get_definition") else null
			if building_def != null:
				completed[StringName(str(_def_get(building_def, "building_id", &"")))] = true
	var missing: Array[StringName] = []
	for entry: Variant in raw_prereqs as Array:
		var prereq_id: StringName = StringName(str(entry))
		if prereq_id != &"" and not completed.has(prereq_id):
			missing.append(prereq_id)
	return missing


func _missing_prerequisite_text(raw: Variant) -> String:
	var names: Array[String] = []
	if raw is Array:
		for entry: Variant in raw as Array:
			var building_id: StringName = StringName(str(entry))
			if building_id != &"":
				names.append(_building_display_name(building_id))
	if names.is_empty():
		return ""
	return "Requires %s" % ", ".join(names)


func _building_role_summary(building_id: StringName) -> String:
	var raw: Variant = _world_call(&"get_building_role_summary", [building_id])
	if raw is String and not (raw as String).strip_edges().is_empty():
		return SkirmishHudFormat.first_line((raw as String).strip_edges(), 34)
	var definition: Variant = _lookup_definition(&"get_building_definition", building_id)
	if definition != null:
		var summary: String = str(_def_get(definition, "role_summary", "")).strip_edges()
		if not summary.is_empty():
			return SkirmishHudFormat.first_line(summary, 34)
	return ""


func _building_display_name(building_id: StringName) -> String:
	var definition: Variant = _lookup_definition(&"get_building_definition", building_id)
	if definition != null:
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if not display_name.is_empty():
			return display_name
	if SkirmishHudFormat.BUILDING_DISPLAY_NAMES.has(building_id):
		return str(SkirmishHudFormat.BUILDING_DISPLAY_NAMES[building_id])
	return String(building_id)


func _unit_display_name(unit_id: StringName) -> String:
	var definition: Variant = _lookup_definition(&"get_unit_definition", unit_id)
	if definition != null:
		var display_name: String = str(definition.get("display_name")).strip_edges()
		if not display_name.is_empty():
			return display_name
	return SkirmishHudFormat.humanize_unit_id(unit_id)


## Reverse map from a building display name (e.g. an upgrade target name such
## as "Guard Tower") to its building id, or empty when nothing matches.
func _building_id_for_display_name(display_name: String) -> StringName:
	var wanted: String = display_name.strip_edges().to_lower()
	if wanted.is_empty():
		return &""
	for building_id: StringName in SkirmishHudFormat.BUILDING_ORDER:
		if _building_display_name(building_id).to_lower() == wanted:
			return building_id
	for building_id: StringName in SkirmishContentRegistry.get_building_ids():
		if _building_display_name(building_id).to_lower() == wanted:
			return building_id
	return &""


func _lookup_definition(method_name: StringName, content_id: StringName) -> Variant:
	if content_id == &"":
		return null
	var raw: Variant = _world_call(method_name, [content_id])
	if raw != null:
		return raw
	match method_name:
		&"get_building_definition":
			return SkirmishContentRegistry.get_building_definition(content_id)
		&"get_unit_definition":
			return SkirmishContentRegistry.get_unit_definition(content_id)
		&"get_technology_definition":
			return SkirmishContentRegistry.get_technology_definition(content_id)
		&"get_age_definition":
			return SkirmishContentRegistry.get_age_definition(content_id)
	return null


func _def_get(definition: Variant, key: String, fallback: Variant = null) -> Variant:
	if definition == null:
		return fallback
	if definition is Dictionary:
		return (definition as Dictionary).get(key, fallback)
	var value: Variant = definition.get(key)
	return value if value != null else fallback


func _definition_cost(definition: Variant) -> Dictionary:
	if definition == null:
		return {}
	if definition is Dictionary:
		var dict: Dictionary = definition as Dictionary
		var raw_dict_cost: Variant = dict.get("cost", null)
		if raw_dict_cost is Dictionary:
			return (raw_dict_cost as Dictionary).duplicate()
		var built: Dictionary = {}
		for kind: String in ["wood", "stone", "gold", "food"]:
			var amount: int = int(dict.get("%s_cost" % kind, 0))
			if amount > 0:
				built[StringName(kind)] = amount
		return built
	if definition.has_method("get_cost"):
		var raw: Variant = definition.call("get_cost")
		if raw is Dictionary:
			return (raw as Dictionary).duplicate()
	var merged: Dictionary = {}
	for prop: String in ["wood_cost", "stone_cost", "gold_cost", "food_cost"]:
		var value: Variant = definition.get(prop)
		if value is int or value is float:
			if int(value) > 0:
				merged[StringName(prop.trim_suffix("_cost"))] = int(value)
	if not merged.is_empty():
		return merged
	var direct: Variant = definition.get("cost")
	return (direct as Dictionary).duplicate() if direct is Dictionary else {}


## Effective training cost for [param unit_id] paid by the local player.
## Nation-specific costs (for example a nation-specific Worker resource) are
## owned by the authoritative world; when the world has no get_unit_cost
## getter or returns an unusable payload, fall back to the static definition
## cost.
func _effective_unit_cost(unit_id: StringName, definition: Variant) -> Dictionary:
	if unit_id != &"" and _has_world_method(&"get_unit_cost"):
		var raw: Variant = _world_call(&"get_unit_cost", [_local_player_id, unit_id])
		if raw is Dictionary:
			var normalized: Dictionary = _normalize_cost_entries(raw as Dictionary)
			if not normalized.is_empty():
				return normalized
	return _definition_cost(definition)


## Keeps only positive numeric cost entries keyed by StringName resource kind.
func _normalize_cost_entries(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for raw_kind: Variant in raw.keys():
		var kind: StringName = StringName(str(raw_kind))
		if kind == &"":
			continue
		var raw_amount: Variant = raw[raw_kind]
		if not (raw_amount is int or raw_amount is float):
			continue
		var amount: int = int(raw_amount)
		if amount > 0:
			out[kind] = amount
	return out


func _definition_text(definition: Variant, key: String) -> String:
	var value: Variant = _def_get(definition, key, null)
	return str(value).strip_edges() if value != null else ""


# --- Affordability / unlock / world facade helpers ---------------------------

func _owned_resource(kind: StringName) -> int:
	match kind:
		&"wood":
			return _wood_value
		&"stone":
			return _stone_value
		&"gold":
			return _gold_value
		&"food":
			return _food_value
	return 0


func _can_afford(cost: Dictionary) -> bool:
	for raw_kind: Variant in cost.keys():
		var kind: StringName = StringName(str(raw_kind))
		var amount: int = int(cost[raw_kind])
		if amount <= 0:
			continue
		if kind == &"wood" or kind == &"stone" or kind == &"gold" or kind == &"food":
			if amount > _owned_resource(kind):
				return false
		else:
			# Unknown resource kinds (e.g. iron/mana) are never shown as dim
			# unless the HUD tracks them; defer to the world gate.
			continue
	return true


func _not_enough_text(cost: Dictionary) -> String:
	var missing: Array[String] = []
	var labels: Dictionary = {
		&"wood": "wood", &"stone": "stone", &"gold": "gold", &"food": "food",
	}
	var order: Array[StringName] = [&"wood", &"stone", &"gold", &"food"]
	for kind: StringName in order:
		if not cost.has(kind):
			continue
		var need: int = int(cost[kind])
		var have: int = _owned_resource(kind)
		if need > have:
			missing.append("%d %s" % [need - have, str(labels.get(kind, String(kind)))])
	if missing.is_empty():
		return "Not enough resources"
	return "Need %s" % ", ".join(missing)


func _unlock_block_text(item_id: StringName) -> String:
	var unlocking_age: Variant = _world_call(&"get_unlocking_age_definition", [item_id])
	if unlocking_age != null:
		var age_name: String = str(unlocking_age.get("display_name")).strip_edges()
		if not age_name.is_empty():
			return "Requires %s" % age_name
	return "Locked"


func _population_capped_for(pop_cost: int) -> bool:
	if _population_cap <= 0 and _population_used <= 0:
		return false
	return _population_used + maxi(pop_cost, 0) > _population_cap


func _bool_world_call(method_name: StringName, args: Array, fallback: bool) -> bool:
	var raw: Variant = _world_call(method_name, args)
	if raw is bool:
		return raw as bool
	return fallback


func _has_world_method(method_name: StringName) -> bool:
	return _world != null and is_instance_valid(_world) and _world.has_method(method_name)


func _world_call(method_name: StringName, args: Array = []) -> Variant:
	if _world == null or not is_instance_valid(_world) or not _world.has_method(method_name):
		return null
	return _world.callv(method_name, args)


func _is_object_alive(candidate: Variant) -> bool:
	if candidate == null or not (candidate is Object):
		return false
	var object: Object = candidate as Object
	if not is_instance_valid(object):
		return false
	if object.has_method("is_alive"):
		return bool(object.call("is_alive"))
	return true


# --- Minimap-side resource column & idle workers -----------------------------

func _process(delta: float) -> void:
	if not is_node_ready():
		return
	advance_under_attack_alert(delta)
	if _result_visible and _result_prompt_label != null:
		var prompt_visible: bool = not ControllerHintBar.is_gamepad_last_input()
		if _result_prompt_label.visible != prompt_visible:
			_result_prompt_label.visible = prompt_visible
	_insights_accumulator += maxf(delta, 0.0)
	if _insights_accumulator < RESOURCE_INSIGHTS_INTERVAL:
		return
	_insights_accumulator = 0.0
	refresh_resource_insights()


## Binds the selection input controller so the idle-worker button can call its
## idle-selection API (duck-typed for compatibility with older controllers).
func set_input_controller(controller: Object) -> void:
	_input_controller = controller
	refresh_resource_insights()


func set_local_player_id(player_id: int) -> void:
	_local_player_id = player_id
	if is_node_ready():
		_territory_panel.set_local_player_id(player_id)
	refresh_resource_insights()
	_on_menu_dirty()


func get_local_player_id() -> int:
	return _local_player_id


## Drops the rolling production-rate samples (fresh baseline on the next
## wallet update) and refreshes the idle/worker insights immediately.
func reset_resource_rates() -> void:
	_resource_rates.reset()
	_worker_counts_cache = {}
	refresh_resource_insights()


## Re-reads live idle-worker and worker-breakdown state and refreshes the
## hovered tooltip when one is open. Safe to call manually in tests.
func refresh_resource_insights() -> void:
	if not is_node_ready() or _idle_workers_button == null:
		return
	_refresh_idle_worker_button()
	if _hovered_resource_kind != &"":
		_worker_counts_cache = _compute_worker_counts()
	if _hovered_resource_kind != &"" or _hovered_idle_button:
		if _can_show_resource_tooltips():
			_show_tooltip_for_hover(_now_seconds())
		else:
			_hide_resource_tooltip()
	elif _resource_tooltip.visible:
		_hide_resource_tooltip()
	_refresh_hero_skill_tiles_if_changed()


func _refresh_idle_worker_button() -> void:
	var next_count: int = _compute_idle_worker_count()
	if _idle_button_initialized and next_count == _idle_worker_count:
		return
	_idle_worker_count = next_count
	_idle_button_initialized = true
	_idle_workers_button.text = ResourceHudRates.format_idle_button(_idle_worker_count)
	_idle_workers_button.disabled = _idle_worker_count <= 0
	_idle_workers_button.mouse_default_cursor_shape = (
		Control.CURSOR_ARROW if _idle_worker_count <= 0 else Control.CURSOR_POINTING_HAND
	)


func _compute_idle_worker_count() -> int:
	if _input_controller != null and is_instance_valid(_input_controller):
		if _input_controller.has_method(&"get_idle_worker_count"):
			var raw: Variant = _input_controller.call(&"get_idle_worker_count")
			if raw is int or raw is float:
				return maxi(int(raw), 0)
			return 0
	if _world != null and is_instance_valid(_world):
		return ResourceHudRates.count_idle_workers(_world, _local_player_id)
	return 0


func _compute_worker_counts() -> Dictionary:
	if _world != null and is_instance_valid(_world):
		return ResourceHudRates.collect_worker_counts(_world, _local_player_id)
	return ResourceHudRates.empty_worker_counts()


func _now_seconds() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _resource_row_control(kind: StringName) -> Control:
	if not _resource_rows.has(kind):
		return null
	var entry: Dictionary = _resource_rows[kind] as Dictionary
	return entry.get("row") as Control


func _apply_row_hover_visual(kind: StringName, hovered: bool) -> void:
	var row: Control = _resource_row_control(kind)
	if row == null:
		return
	row.modulate = Color(1.16, 1.12, 1.02, 1.0) if hovered else Color.WHITE


func _can_show_resource_tooltips() -> bool:
	return (
		_hud_visible and not _input_blocked and not _result_visible
		and not is_inspect_open() and _root != null and _root.visible
	)


func _clear_resource_hover() -> void:
	if not is_node_ready():
		return
	if _hovered_resource_kind != &"":
		_apply_row_hover_visual(_hovered_resource_kind, false)
	_hovered_resource_kind = &""
	_hovered_idle_button = false
	_hide_resource_tooltip()


func _hide_resource_tooltip() -> void:
	if _resource_tooltip != null and _resource_tooltip.visible:
		_resource_tooltip.visible = false
	if _resource_tooltip_label != null:
		_resource_tooltip_label.text = ""


func _on_resource_row_mouse_entered(kind: StringName) -> void:
	if not is_node_ready() or not ResourceHudRates.RESOURCE_LABELS.has(kind):
		return
	if _hovered_resource_kind != &"" and _hovered_resource_kind != kind:
		_apply_row_hover_visual(_hovered_resource_kind, false)
	_hovered_resource_kind = kind
	_hovered_idle_button = false
	_apply_row_hover_visual(kind, true)
	refresh_resource_insights()


func _on_resource_row_mouse_exited(kind: StringName) -> void:
	if _hovered_resource_kind != kind:
		return
	_hovered_resource_kind = &""
	_apply_row_hover_visual(kind, false)
	if not _hovered_idle_button:
		_hide_resource_tooltip()


func _on_idle_workers_button_mouse_entered() -> void:
	if not is_node_ready():
		return
	if _hovered_resource_kind != &"":
		_apply_row_hover_visual(_hovered_resource_kind, false)
		_hovered_resource_kind = &""
	_hovered_idle_button = true
	refresh_resource_insights()


func _on_idle_workers_button_mouse_exited() -> void:
	if not _hovered_idle_button:
		return
	_hovered_idle_button = false
	_hide_resource_tooltip()


func _on_idle_workers_button_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			_idle_click_additive = mouse_event.shift_pressed or Input.is_key_pressed(KEY_SHIFT)


func _on_idle_workers_button_pressed() -> void:
	var additive: bool = (
		_idle_click_additive
		or Input.is_key_pressed(KEY_SHIFT)
		or Input.is_action_pressed(&"add_to_selection")
	)
	_idle_click_additive = false
	press_idle_workers_button(additive)


## Simulates/invokes the idle-worker button action. Additive (Shift+click)
## selects every idle worker; a plain press selects the next one.
func press_idle_workers_button(additive: bool = false) -> bool:
	if not is_node_ready() or _idle_workers_button == null:
		return false
	_refresh_idle_worker_button()
	if _idle_worker_count <= 0:
		return false
	var selected: bool = _select_idle_workers_via_controller(additive)
	refresh_resource_insights()
	return selected


func _select_idle_workers_via_controller(additive: bool) -> bool:
	if _input_controller == null or not is_instance_valid(_input_controller):
		return false
	var method_name: StringName = &"select_all_idle_workers" if additive else &"select_next_idle_worker"
	if not _input_controller.has_method(method_name):
		method_name = &"select_next_idle_worker" if _input_controller.has_method(&"select_next_idle_worker") else &""
	if method_name == &"":
		return false
	var result: Variant = _input_controller.call(method_name)
	if result is bool:
		return result as bool
	return true


func _show_tooltip_for_hover(now_seconds: float) -> void:
	if _resource_tooltip == null or _resource_tooltip_label == null:
		return
	var text: String = ""
	var anchor_rect := Rect2()
	var anchor_right: float = 0.0
	if _hovered_resource_kind != &"":
		var rate: float = _resource_rates.get_rate_per_minute(_hovered_resource_kind, now_seconds)
		text = ResourceHudRates.format_tooltip(
			_hovered_resource_kind, rate, _worker_counts_cache, _passive_tooltip_lines(_hovered_resource_kind)
		)
		var row: Control = _resource_row_control(_hovered_resource_kind)
		if row != null:
			anchor_rect = row.get_global_rect()
		if _resource_column != null:
			anchor_right = _resource_column.get_global_rect().end.x
		else:
			anchor_right = anchor_rect.end.x
	elif _hovered_idle_button and _idle_workers_button != null:
		text = ResourceHudRates.IDLE_TOOLTIP_TEXT
		anchor_rect = _idle_workers_button.get_global_rect()
		anchor_right = anchor_rect.end.x
	if text.is_empty():
		_hide_resource_tooltip()
		return
	_resource_tooltip_label.text = text
	_resource_tooltip.visible = true
	_resource_tooltip.reset_size()
	var tip_size: Vector2 = _resource_tooltip.get_combined_minimum_size()
	var viewport_size: Vector2 = get_viewport_size()
	var x: float = anchor_right + TOOLTIP_GAP
	x = clampf(x, 8.0, maxf(viewport_size.x - tip_size.x - 8.0, 8.0))
	var y: float = anchor_rect.position.y + (anchor_rect.size.y - tip_size.y) * 0.5
	y = clampf(y, 8.0, maxf(viewport_size.y - tip_size.y - 8.0, 8.0))
	_resource_tooltip.global_position = Vector2(roundf(x), roundf(y))
	_resource_tooltip.size = tip_size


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
	return _idle_worker_count


func get_idle_workers_tooltip_text() -> String:
	return ResourceHudRates.IDLE_TOOLTIP_TEXT


func get_resource_tooltip() -> Control:
	return _resource_tooltip


func get_resource_tooltip_label() -> Label:
	return _resource_tooltip_label


func is_resource_tooltip_visible() -> bool:
	return _resource_tooltip != null and _resource_tooltip.visible


func get_resource_tooltip_text(kind: StringName) -> String:
	var rate: float = _resource_rates.get_rate_per_minute(kind, _now_seconds())
	return ResourceHudRates.format_tooltip(kind, rate, _compute_worker_counts(), _passive_tooltip_lines(kind))


## Passive income condition/status lines for the local player (empty when the
## world has no breakdown API, e.g. menu/stub worlds in tests).
func _passive_tooltip_lines(kind: StringName) -> Array[String]:
	if _world == null or not is_instance_valid(_world) or not _world.has_method("get_passive_income_breakdown"):
		return [] as Array[String]
	var breakdown: Variant = _world.call("get_passive_income_breakdown", _local_player_id)
	if not (breakdown is Dictionary):
		return [] as Array[String]
	return PassiveIncomeRules.format_hud_passive_lines(breakdown as Dictionary, kind)


func get_resource_rate_per_minute(kind: StringName, now_seconds: float = -1.0) -> float:
	var now: float = _now_seconds() if now_seconds < 0.0 else now_seconds
	return _resource_rates.get_rate_per_minute(kind, now)


func get_column_value_text(kind: StringName) -> String:
	if not _resource_rows.has(kind):
		return ""
	var entry: Dictionary = _resource_rows[kind] as Dictionary
	var label: Label = entry.get("value") as Label
	return label.text if label != null else ""


# --- Top-right bar: menu button + compact chat box ---------------------------

func _setup_top_bar() -> void:
	_menu_button.text = MENU_BUTTON_TEXT
	_menu_button.tooltip_text = MENU_BUTTON_TOOLTIP
	_menu_button.focus_mode = Control.FOCUS_ALL
	_menu_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_menu_button.pressed.connect(_on_menu_button_pressed)
	_chat_glyph.texture = SkirmishHudIcons.get_icon(&"action.chat")
	WarsOfZurnaTheme.apply_line_edit(_chat_input, 13)
	for state: String in ["normal", "focus"]:
		var box: StyleBoxFlat = _chat_input.get_theme_stylebox(state) as StyleBoxFlat
		if box != null:
			var compact: StyleBoxFlat = box.duplicate() as StyleBoxFlat
			compact.content_margin_left = 8.0
			compact.content_margin_right = 8.0
			compact.content_margin_top = 3.0
			compact.content_margin_bottom = 3.0
			_chat_input.add_theme_stylebox_override(state, compact)
	_chat_input.placeholder_text = CHAT_PLACEHOLDER
	_chat_input.tooltip_text = CHAT_INPUT_TOOLTIP
	_chat_input.max_length = ChatPolicy.MAX_MESSAGE_LENGTH
	_chat_input.text_submitted.connect(_on_chat_input_submitted)
	_chat_input.gui_input.connect(_on_chat_input_gui_input)
	_chat_input.focus_entered.connect(_on_chat_input_focus_entered)
	if _chat_box != null and not _chat_box.gui_input.is_connected(_on_chat_box_gui_input):
		_chat_box.gui_input.connect(_on_chat_box_gui_input)
	_chat_send_button.text = CHAT_SEND_BUTTON_TEXT
	_chat_send_button.tooltip_text = CHAT_SEND_BUTTON_TOOLTIP
	_chat_send_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_chat_send_button.pressed.connect(_on_chat_send_button_pressed)
	_chat_log_button.text = CHAT_LOG_BUTTON_TEXT
	_chat_log_button.tooltip_text = CHAT_LOG_BUTTON_TOOLTIP
	_chat_log_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_chat_log_button.pressed.connect(_on_chat_log_button_pressed)
	_chat_unread_badge.visible = false
	_setup_chat_panel()


func _setup_chat_panel() -> void:
	_chat_panel = ChatPanel.new()
	_chat_panel.name = "ChatPanel"
	_root.add_child(_chat_panel)
	_chat_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.move_child(_chat_panel, _result_overlay.get_index())
	_chat_panel.set_log_only(true)
	_chat_panel.configure_local(false, 1, 0)
	_chat_panel.get_toggle_button().visible = false
	_chat_panel.set_process_input(false)
	_chat_panel.set_process_unhandled_key_input(false)
	_chat_panel.message_submitted.connect(_on_chat_message_submitted)
	_chat_panel.chat_closed.connect(_on_chat_panel_closed)
	_chat_panel.append_system(CHAT_SYSTEM_LINE)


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
	_submit_compact_chat()


func _on_chat_log_button_pressed() -> void:
	if _is_chat_log_open():
		_close_chat_log(true)
		return
	_open_chat_log()
	if _is_chat_input_editable() and not _chat_input.has_focus():
		_chat_input.grab_focus()


func _on_chat_input_focus_entered() -> void:
	if _is_chat_input_editable():
		_open_chat_log()
		_chat_input.grab_focus()


## Clicking anywhere on the chat bubble/box (glyph, padding, input) focuses
## the text field instead of leaking the click to the world.
func _on_chat_box_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return
	if not _is_chat_input_editable():
		return
	_chat_box.accept_event()
	focus_chat_input()


## Focuses the compact chat input (opening the log) when chat is available.
func focus_chat_input() -> bool:
	if _chat_input == null or not _is_chat_input_editable():
		return false
	_open_chat_log()
	if not _chat_input.has_focus():
		_chat_input.grab_focus()
	return _chat_input.has_focus()


## True while any editable text field in this HUD's viewport owns focus.
func is_text_input_focused() -> bool:
	return TextFocusGuard.has_text_focus(self)


func _on_chat_input_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE:
		_chat_input.accept_event()
		_chat_input.release_focus()
		_close_chat_log(true)


func _on_chat_input_submitted(_text: String) -> void:
	_submit_compact_chat()


func _submit_compact_chat() -> bool:
	if _chat_panel == null or not _is_chat_input_editable():
		return false
	_chat_panel.set_text(_chat_input.text)
	var result: Dictionary = _chat_panel.submit_current_text()
	var ok: bool = bool(result.get("ok", false))
	if ok:
		_chat_input.text = ""
	_open_chat_log()
	_apply_top_band_layout()
	return ok


func _on_chat_message_submitted(channel: StringName, text: String) -> void:
	chat_message_submitted.emit(channel, text)
	if _chat_client != null and is_instance_valid(_chat_client) and _chat_client.has_method("send_chat"):
		_chat_client.call("send_chat", channel, text)
		_sync_chat_from_client()
		return
	if _chat_panel == null:
		return
	var entry: Dictionary = ChatPolicy.make_entry(
		0, channel, _chat_local_slot, _chat_local_name, _chat_local_team_id,
		text, int(Time.get_ticks_msec())
	)
	_chat_panel.append_local_entry(entry)
	if _is_chat_log_open():
		_apply_top_band_layout()


func _on_chat_panel_closed() -> void:
	if _chat_input != null and _chat_input.has_focus():
		_chat_input.release_focus()
	_refresh_chat_unread_badge()


func _open_chat_log() -> void:
	if _chat_panel == null or not _hud_visible or _input_blocked or _result_visible:
		return
	var was_open: bool = _chat_panel.is_open()
	if not was_open:
		_chat_panel.open_chat()
	if not was_open and _chat_client != null and is_instance_valid(_chat_client) and _chat_client.has_method("mark_chat_read"):
		_chat_client.call("mark_chat_read")
		_chat_unread_count = 0
	_apply_top_band_layout()
	_refresh_chat_unread_badge()


func _close_chat_log(release_focus: bool = false) -> void:
	if _chat_panel != null and _chat_panel.is_open():
		_chat_panel.close_chat()
	if release_focus and _chat_input != null and _chat_input.has_focus():
		_chat_input.release_focus()
	_refresh_chat_unread_badge()


func _is_chat_log_open() -> bool:
	return _chat_panel != null and _chat_panel.is_open()


func _is_chat_input_editable() -> bool:
	if _chat_input == null or not _hud_visible or _input_blocked or _result_visible:
		return false
	if _chat_client != null and is_instance_valid(_chat_client) and _chat_client.has_method("can_use_chat"):
		return bool(_chat_client.call("can_use_chat"))
	return true


func _refresh_chat_input_state() -> void:
	if _chat_input == null or _chat_send_button == null:
		return
	var enabled: bool = _is_chat_input_editable()
	_chat_input.editable = enabled
	_chat_input.focus_mode = Control.FOCUS_CLICK if enabled else Control.FOCUS_NONE
	_chat_send_button.disabled = not enabled
	var client_unavailable: bool = (
		_chat_client != null and is_instance_valid(_chat_client)
		and _chat_client.has_method("can_use_chat") and not bool(_chat_client.call("can_use_chat"))
	)
	_chat_input.placeholder_text = CHAT_UNAVAILABLE_PLACEHOLDER if client_unavailable else CHAT_PLACEHOLDER
	if _chat_panel != null:
		_chat_panel.set_input_enabled(enabled)
	_chat_input.mouse_default_cursor_shape = Control.CURSOR_IBEAM if enabled else Control.CURSOR_ARROW


func _refresh_chat_unread_badge() -> void:
	if _chat_unread_badge == null or _chat_log_button == null:
		return
	var show_badge: bool = _chat_unread_count > 0 and not _is_chat_log_open()
	_chat_unread_badge.visible = show_badge
	_chat_unread_badge.text = "9+" if _chat_unread_count > 9 else str(_chat_unread_count)
	if _chat_unread_count > 0:
		_chat_log_button.tooltip_text = "%s — %d unread" % [CHAT_LOG_BUTTON_TOOLTIP, _chat_unread_count]
	else:
		_chat_log_button.tooltip_text = CHAT_LOG_BUTTON_TOOLTIP


## Binds a server-authoritative chat client (DedicatedRoomClient shape:
## send_chat, can_use_chat, get_chat_entries, get_unread_chat_count,
## mark_chat_read, has_team_ally, chat_changed, chat_notice). Pass null to
## return to the offline local echo used by Skirmish vs AI.
func configure_chat(chat_client: Object, local_slot: int = 1, local_team_id: int = 0, local_player_name: String = LOCAL_PLAYER_NAME) -> void:
	if _chat_panel == null:
		return
	if _chat_client != null and is_instance_valid(_chat_client):
		var changed_cb := Callable(self, "_on_chat_client_changed")
		var notice_cb := Callable(self, "_on_chat_client_notice")
		if _chat_client.has_signal("chat_changed") and _chat_client.is_connected("chat_changed", changed_cb):
			_chat_client.disconnect("chat_changed", changed_cb)
		if _chat_client.has_signal("chat_notice") and _chat_client.is_connected("chat_notice", notice_cb):
			_chat_client.disconnect("chat_notice", notice_cb)
	_chat_client = chat_client
	_chat_local_slot = maxi(local_slot, 0)
	_chat_local_team_id = maxi(local_team_id, 0)
	_chat_local_name = local_player_name if not local_player_name.strip_edges().is_empty() else LOCAL_PLAYER_NAME
	_chat_team_available = false
	if _chat_client != null and is_instance_valid(_chat_client):
		if _chat_client.has_method("has_team_ally"):
			_chat_team_available = bool(_chat_client.call("has_team_ally"))
		var changed_cb: Callable = Callable(self, "_on_chat_client_changed")
		var notice_cb: Callable = Callable(self, "_on_chat_client_notice")
		if _chat_client.has_signal("chat_changed") and not _chat_client.is_connected("chat_changed", changed_cb):
			_chat_client.connect("chat_changed", changed_cb)
		if _chat_client.has_signal("chat_notice") and not _chat_client.is_connected("chat_notice", notice_cb):
			_chat_client.connect("chat_notice", notice_cb)
	_chat_unread_count = 0
	_chat_panel.configure_local(_chat_team_available, maxi(_chat_local_slot, 1), _chat_local_team_id)
	if _chat_client == null:
		_chat_panel.set_entries([])
		_chat_panel.append_system(CHAT_SYSTEM_LINE)
	else:
		_sync_chat_from_client()
	_refresh_chat_input_state()
	_refresh_chat_unread_badge()


func _sync_chat_from_client() -> void:
	if _chat_panel == null or _chat_client == null or not is_instance_valid(_chat_client):
		return
	var raw_entries: Variant = _chat_client.call("get_chat_entries") if _chat_client.has_method("get_chat_entries") else []
	var entries: Array[Dictionary] = []
	if raw_entries is Array:
		for item: Variant in raw_entries as Array:
			if item is Dictionary:
				entries.append(item as Dictionary)
	_chat_panel.set_entries(entries, _chat_local_team_id)
	if _chat_client.has_method("get_unread_chat_count"):
		_chat_unread_count = maxi(int(_chat_client.call("get_unread_chat_count")), 0)
	if _is_chat_log_open() and _chat_client.has_method("mark_chat_read"):
		_chat_client.call("mark_chat_read")
		_chat_unread_count = 0
	if _is_chat_log_open():
		_apply_top_band_layout()
	_refresh_chat_input_state()
	_refresh_chat_unread_badge()


func _on_chat_client_changed() -> void:
	_sync_chat_from_client()


func _on_chat_client_notice(message: String) -> void:
	if _chat_panel != null and not message.is_empty():
		_chat_panel.set_notice(message)
		if _is_chat_log_open():
			_apply_top_band_layout()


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
	if not is_node_ready() or not is_instance_valid(_command_menu):
		return false
	if not _command_menu.get_all_tile_ids().has(tile_id):
		return false
	var target: Dictionary = _resolve_inspect_target_for_tile(tile_id)
	if target.is_empty():
		return false
	return open_inspect(target)


## Opens the inspect page for the current selection (selection card / header).
func open_selection_inspect() -> bool:
	if not is_node_ready():
		return false
	var target: Dictionary = _resolve_selection_inspect_target()
	if target.is_empty():
		return false
	return open_inspect(target)


## Opens the inspect page for relic [param relic_id]; an optional pickup/loot
## dictionary adds its current site status to the page.
func open_relic_inspect(relic_id: StringName, pickup: Dictionary = {}) -> bool:
	if relic_id == &"":
		return false
	var target: Dictionary = {
		"kind": &"relic", "id": String(relic_id), "icon_key": &"action.hero",
	}
	if not pickup.is_empty():
		target["pickup"] = pickup.duplicate(true)
	return open_inspect(target)


## Opens the full-screen inspect overlay on [param target]. While open the scene
## tree is paused (restored on close unless it was already paused), Help is
## closed first and Esc closes inspect before anything else.
func open_inspect(target: Dictionary) -> bool:
	if not is_node_ready() or target.is_empty():
		return false
	_ensure_inspect_overlay()
	if _inspect_overlay == null:
		return false
	if is_help_open():
		close_help()
	var was_open: bool = _inspect_overlay.is_open()
	if not was_open:
		_inspect_paused_tree = false
		var tree: SceneTree = get_tree()
		if tree != null and not tree.paused:
			tree.paused = true
			_inspect_paused_tree = true
	_inspect_target = target.duplicate(true)
	var page: Dictionary = InspectContentBuilder.build(_inspect_target)
	_inspect_overlay.set_thumbnail_cache(_building_thumbnails)
	_inspect_overlay.open(page)
	if not was_open:
		inspect_toggled.emit(true)
	return true


## Closes the inspect overlay and restores the tree pause state when the HUD
## was the one that paused it.
func close_inspect() -> void:
	if _inspect_overlay != null and _inspect_overlay.is_open():
		_inspect_overlay.close()
	else:
		_release_inspect_pause()


func is_inspect_open() -> bool:
	return _inspect_overlay != null and _inspect_overlay.is_open()


func get_inspect_overlay() -> InspectOverlay:
	_ensure_inspect_overlay()
	return _inspect_overlay


## Last resolved inspect target dictionary (empty before the first open).
func get_inspect_target() -> Dictionary:
	return _inspect_target.duplicate(true)


func _ensure_inspect_overlay() -> void:
	if _inspect_overlay != null and is_instance_valid(_inspect_overlay):
		return
	if not is_node_ready():
		return
	_inspect_overlay = InspectOverlay.new()
	_inspect_overlay.name = "InspectOverlay"
	add_child(_inspect_overlay)
	if _building_thumbnails != null:
		_inspect_overlay.set_thumbnail_cache(_building_thumbnails)
	if not _inspect_overlay.closed.is_connected(_on_inspect_closed):
		_inspect_overlay.closed.connect(_on_inspect_closed)


func _on_inspect_closed() -> void:
	_release_inspect_pause()
	inspect_toggled.emit(false)


func _release_inspect_pause() -> void:
	if not _inspect_paused_tree:
		return
	_inspect_paused_tree = false
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false


func _inspect_disabled_tile_at(point: Vector2) -> bool:
	if not is_instance_valid(_command_menu) or not _command_menu.is_visible_in_tree():
		return false
	if not _command_menu.get_global_rect().has_point(point):
		return false
	for tile_id: String in _command_menu.get_tile_ids():
		var button: Button = _command_menu.get_tile_button(tile_id)
		if button == null or not button.is_visible_in_tree() or not button.disabled:
			continue
		if button.get_global_rect().has_point(point):
			get_viewport().set_input_as_handled()
			open_inspect_tile(tile_id)
			return true
	return false


func _on_menu_tile_inspected(_action: StringName, tile_id: String) -> void:
	open_inspect_tile(tile_id)


func _on_menu_header_inspected() -> void:
	open_selection_inspect()


func _with_inspect_kind(base: Dictionary, kind: StringName, id: StringName) -> Dictionary:
	var target: Dictionary = base.duplicate(true)
	target["kind"] = kind
	target["id"] = String(id)
	return target


func _local_hero_definition() -> HeroDefinition:
	var raw: Variant = _world_call(&"get_player_hero_definition", [_local_player_id])
	if raw is HeroDefinition:
		return raw as HeroDefinition
	var nation_raw: Variant = _world_call(&"get_player_nation_id", [_local_player_id])
	if nation_raw != null:
		var hero_def: HeroDefinition = NationHeroCatalog.get_nation_hero_definition_by_id(StringName(str(nation_raw)))
		if hero_def != null:
			return hero_def
	return NationHeroCatalog.get_nation_hero_definition_by_id(NationRegistry.get_default_player_nation_id())


## Adds live passive-income (`passive_income`) and effective-max-health
## (`health_base_max` / `health_note`) fields to a building inspect target.
func _enrich_building_inspect_target(
	target: Dictionary,
	building_id: StringName,
	entity_id: int = 0,
	effective_hp_max: float = 0.0
) -> Dictionary:
	SkirmishInspectLiveFields.enrich_building_target(
		target, _world, _local_player_id, building_id, entity_id, effective_hp_max
	)
	return target


func _unit_inspect_target(base: Dictionary, unit_id: StringName) -> Dictionary:
	var target: Dictionary = base.duplicate(true)
	if unit_id == &"":
		return target
	var hero_def: HeroDefinition = NationHeroCatalog.get_hero_definition(unit_id)
	if hero_def != null:
		target["kind"] = &"hero"
		target["id"] = String(hero_def.hero_id)
		return target
	target["kind"] = &"unit"
	target["id"] = String(unit_id)
	var definition: Variant = _lookup_definition(&"get_unit_definition", unit_id)
	target["cost_override"] = _effective_unit_cost(unit_id, definition)
	return target


func _resolve_inspect_target_for_tile(tile_id: String) -> Dictionary:
	var tile: Dictionary = _command_menu.get_tile_data(tile_id)
	var action: StringName = StringName(str(tile.get("action", &"")))
	var raw_meta: Variant = tile.get("meta", {})
	var meta: Dictionary = raw_meta as Dictionary if raw_meta is Dictionary else {}
	var base: Dictionary = {
		"tile_id": tile_id,
		"icon_key": StringName(str(tile.get("icon_key", &""))),
	}
	var state_text: String = str(tile.get("state_text", "")).strip_edges()
	if not state_text.is_empty():
		base["state_text"] = state_text
	if tile.has("state"):
		base["state"] = str(tile.get("state", ""))
	match action:
		&"build":
			var building_id: StringName = StringName(str(meta.get("building_id", tile.get("building_id", tile_id))))
			return _enrich_building_inspect_target(_with_inspect_kind(base, &"building", building_id), building_id)
		&"train":
			return _unit_inspect_target(base, StringName(str(meta.get("unit_id", tile_id))))
		&"research":
			return _with_inspect_kind(base, &"technology", StringName(str(meta.get("tech_id", tile_id))))
		&"age":
			var age_id: StringName = _next_age_id if _next_age_id != &"" else _current_age_id
			if age_id == &"" and tile_id.begins_with("age:"):
				age_id = StringName(tile_id.trim_prefix("age:"))
			if _next_age_id == &"" or not _age_advance_visible:
				base["final_age"] = true
			if age_id == &"":
				return _resolve_selection_inspect_target()
			return _with_inspect_kind(base, &"age", age_id)
		&"upgrade":
			var target_building: StringName = StringName(str(meta.get("building_id", tile.get("building_id", tile.get("target_id", &"")))))
			if target_building == &"":
				target_building = _building_id_for_display_name(str(tile.get("name", "")))
			var selected_info: Dictionary = _selected_building_info()
			var source_id: StringName = StringName(str(selected_info.get("building_id", &"")))
			if source_id != &"":
				base["upgrade_from_id"] = source_id
			var raw_upgrade_cost: Variant = tile.get("cost", {})
			if raw_upgrade_cost is Dictionary and not (raw_upgrade_cost as Dictionary).is_empty():
				base["cost_override"] = (raw_upgrade_cost as Dictionary).duplicate(true)
			if tile.has("time"):
				base["time"] = float(tile.get("time", 0.0))
			if target_building == &"":
				return _resolve_selection_inspect_target()
			var upgrade_target: Dictionary = _with_inspect_kind(base, &"building", target_building)
			return _enrich_building_inspect_target(
				upgrade_target, target_building, int(selected_info.get("entity_id", 0))
			)
		&"hero_skill":
			var ability_id: StringName = StringName(str(meta.get("ability_id", tile.get("ability_id", &""))))
			if ability_id == &"":
				ability_id = get_hero_skill_tile_ability_id(tile_id)
			if ability_id == &"":
				return {}
			return _with_inspect_kind(base, &"ability", ability_id)
		&"recall_hero":
			var hero_id: StringName = StringName(str(meta.get("hero_id", &"")))
			if hero_id == &"":
				var hero_def: HeroDefinition = _local_hero_definition()
				if hero_def != null:
					hero_id = hero_def.hero_id
			var raw_recall_cost: Variant = tile.get("cost", {})
			if raw_recall_cost is Dictionary and not (raw_recall_cost as Dictionary).is_empty():
				base["cost_override"] = (raw_recall_cost as Dictionary).duplicate(true)
			return _with_inspect_kind(base, &"recall", hero_id)
		&"specialize":
			var spec_id: StringName = StringName(str(meta.get("specialization_id", "")))
			if spec_id == &"":
				spec_id = StringName(tile_id.trim_prefix("spec:"))
			if spec_id == &"":
				return {}
			var raw_spec_cost: Variant = tile.get("cost", {})
			if raw_spec_cost is Dictionary and not (raw_spec_cost as Dictionary).is_empty():
				base["cost_override"] = (raw_spec_cost as Dictionary).duplicate(true)
			return _with_inspect_kind(base, &"specialization", spec_id)
		&"drill":
			var drill_unit: StringName = StringName(str(meta.get("unit_id", &"")))
			if drill_unit == &"":
				return _resolve_selection_inspect_target()
			return _drill_inspect_target(base, drill_unit, meta, tile, state_text)
	if meta.has("unit_id"):
		var chip_unit: StringName = StringName(str(meta.get("unit_id", &"")))
		if chip_unit != &"":
			return _unit_inspect_target(base, chip_unit)
	return _resolve_selection_inspect_target()


func _drill_inspect_target(
	base: Dictionary, unit_id: StringName, meta: Dictionary, tile: Dictionary, state_text: String
) -> Dictionary:
	var building_entity_id: int = int(meta.get("building_entity_id", 0))
	var building_id: StringName = StringName(str(meta.get("building_definition_id", &"")))
	var drill_time: float = 0.0
	for option: Dictionary in _drill_options:
		if int(option.get("building_entity_id", 0)) != building_entity_id:
			continue
		if StringName(str(option.get("unit_id", &""))) != unit_id:
			continue
		drill_time = float(option.get("time", 0.0))
		if building_id == &"":
			building_id = StringName(str(option.get("building_id", &"")))
		break
	var raw_cost: Variant = tile.get("cost", {})
	var drill_cost: Dictionary = (raw_cost as Dictionary).duplicate(true) if raw_cost is Dictionary else {}
	var target: Dictionary = _unit_inspect_target(base, unit_id)
	target["drill"] = {
		"cost": drill_cost, "time": drill_time, "building_id": building_id, "state_text": state_text,
	}
	return target


func _resolve_selection_inspect_target() -> Dictionary:
	if not _selection_present or _selection_ctx.is_empty():
		return {}
	var ctx: Dictionary = _selection_ctx
	var kind_text: String = str(ctx.get("kind", ""))
	var icon_key: StringName = StringName(str(ctx.get("icon_key", &"")))
	var entity_id: int = int(ctx.get("entity_id", 0))
	var selection_copy: Dictionary = ctx.duplicate(true)
	selection_copy["chips"] = _selection_chips.duplicate(true)
	var base: Dictionary = {"icon_key": icon_key, "selection": selection_copy}
	if kind_text == "unit":
		var hero_entity_id: int = _selection_hero_entity_id()
		if hero_entity_id > 0 and hero_entity_id == entity_id:
			var hero_def: HeroDefinition = _local_hero_definition()
			if hero_def != null:
				return _with_inspect_kind(base, &"hero", hero_def.hero_id)
		if NationHeroCatalog.get_hero_definition(icon_key) != null:
			return _with_inspect_kind(base, &"hero", icon_key)
		var target: Dictionary = _unit_inspect_target(base, icon_key)
		if str(target.get("id", "")).is_empty():
			return _with_inspect_kind(base, &"selection", StringName(str(ctx.get("context_key", "selection"))))
		return target
	if kind_text == "building":
		var building_id: StringName = StringName(str(ctx.get("building_id", &"")))
		if building_id == &"":
			building_id = icon_key
		if building_id != &"":
			var building_target: Dictionary = _with_inspect_kind(base, &"building", building_id)
			return _enrich_building_inspect_target(
				building_target, building_id, entity_id, float(ctx.get("hp_max", 0.0))
			)
		return _with_inspect_kind(base, &"selection", StringName(str(ctx.get("context_key", "selection"))))
	if kind_text == "resource_node":
		return _with_inspect_kind(base, &"resource", icon_key)
	if kind_text == "multi":
		if _selection_chips.size() == 1 and _selection_chips[0] is Dictionary:
			var chip: Dictionary = _selection_chips[0] as Dictionary
			var chip_unit: StringName = StringName(str(chip.get("unit_id", &"")))
			if chip_unit != &"":
				return _unit_inspect_target(base, chip_unit)
		return _with_inspect_kind(base, &"selection", StringName(str(ctx.get("context_key", "selection"))))
	if kind_text.is_empty():
		return {}
	return _with_inspect_kind(base, &"selection", StringName(str(ctx.get("context_key", "selection"))))


# --- Help Codex overlay -------------------------------------------------------

## Opens the Help Codex overlay above the HUD. While it is open the battle is
## paused through the scene tree (restored on close unless the tree was already
## paused), and the overlay itself consumes Esc and toggle_help to close.
func open_help(section_id: StringName = &"") -> void:
	if not is_node_ready():
		return
	_ensure_help_overlay()
	if _help_overlay == null:
		return
	if _help_overlay.is_open():
		_help_overlay.open(section_id)
		return
	_help_paused_tree = false
	var tree: SceneTree = get_tree()
	if tree != null and not tree.paused:
		tree.paused = true
		_help_paused_tree = true
	_help_overlay.open(section_id)
	help_toggled.emit(true)


## Closes the Help Codex overlay and restores the tree pause state when the HUD
## was the one that paused it.
func close_help() -> void:
	if _help_overlay != null and _help_overlay.is_open():
		_help_overlay.close()
	else:
		_release_help_pause()


func is_help_open() -> bool:
	return _help_overlay != null and _help_overlay.is_open()


func get_help_overlay() -> HelpOverlay:
	_ensure_help_overlay()
	return _help_overlay


func _ensure_help_overlay() -> void:
	if _help_overlay != null and is_instance_valid(_help_overlay):
		return
	if not is_node_ready():
		return
	var packed: PackedScene = load(HELP_OVERLAY_SCENE_PATH) as PackedScene
	if packed == null:
		return
	_help_overlay = packed.instantiate() as HelpOverlay
	if _help_overlay == null:
		return
	_help_overlay.name = "HelpOverlay"
	add_child(_help_overlay)
	if not _help_overlay.closed.is_connected(_on_help_closed):
		_help_overlay.closed.connect(_on_help_closed)


func _on_help_closed() -> void:
	_release_help_pause()
	help_toggled.emit(false)


func _release_help_pause() -> void:
	if not _help_paused_tree:
		return
	_help_paused_tree = false
	var tree: SceneTree = get_tree()
	if tree != null:
		tree.paused = false


func _exit_tree() -> void:
	_release_help_pause()
	_release_inspect_pause()
	_kill_onboarding_hint_tween()


# --- First-match onboarding hints ---------------------------------------------

## Shows the first-match hint card when this profile has not completed the
## sequence yet, the HUD is bound to a world and the environment is not
## headless (tests force it with [method OnboardingHints.set_force_visible]).
func maybe_show_first_match_hints() -> bool:
	if _onboarding_hint_active:
		return true
	if _onboarding_hint_finished or not onboarding_hints_enabled:
		return false
	if _world == null or not is_node_ready():
		return false
	if OnboardingHints.should_skip_for_environment():
		return false
	if OnboardingHints.has_seen_first_match_hints():
		_onboarding_hint_finished = true
		return false
	_begin_onboarding_hints()
	return _onboarding_hint_active


func _maybe_start_onboarding_hints() -> void:
	maybe_show_first_match_hints()


func _begin_onboarding_hints() -> void:
	_onboarding_hint_index = 0
	_onboarding_hint_active = true
	_onboarding_hint_finished = false
	_ensure_onboarding_hint_pill()
	_refresh_onboarding_hint_view()
	_animate_onboarding_hint_in()


## Advances to the next hint; advancing past the last hint completes the
## sequence and records the seen flag. Returns false when no hint is active.
func advance_onboarding_hint() -> bool:
	if not _onboarding_hint_active:
		return false
	var count: int = OnboardingHints.get_hint_count()
	if _onboarding_hint_index + 1 >= count:
		_finish_onboarding_hints()
		return true
	_onboarding_hint_index += 1
	_refresh_onboarding_hint_view()
	_animate_onboarding_hint_in()
	return true


## Dismisses the whole sequence (Esc, Skip or Dismiss) and records the seen
## flag so the hints do not repeat for this profile.
func dismiss_onboarding_hints() -> bool:
	if not _onboarding_hint_active:
		return false
	_finish_onboarding_hints()
	return true


func is_onboarding_hint_active() -> bool:
	return _onboarding_hint_active


func is_onboarding_hint_visible() -> bool:
	return _onboarding_hint_pill != null and _onboarding_hint_pill.visible


func get_onboarding_hint_index() -> int:
	return _onboarding_hint_index


func get_onboarding_hint_count() -> int:
	return OnboardingHints.get_hint_count()


func get_onboarding_hint_text() -> String:
	if not _onboarding_hint_active:
		return ""
	return OnboardingHints.get_hint(_onboarding_hint_index)


func get_onboarding_hint_pill() -> Control:
	return _onboarding_hint_pill


func _finish_onboarding_hints() -> void:
	_onboarding_hint_active = false
	_onboarding_hint_finished = true
	OnboardingHints.mark_first_match_hints_seen()
	_sync_onboarding_hint_view()


func _ensure_onboarding_hint_pill() -> void:
	if _onboarding_hint_pill != null and is_instance_valid(_onboarding_hint_pill):
		return
	var pill := PanelContainer.new()
	pill.name = "OnboardingHintPill"
	pill.mouse_filter = Control.MOUSE_FILTER_STOP
	pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pill.anchor_left = 0.5
	pill.anchor_right = 0.5
	pill.anchor_top = 1.0
	pill.anchor_bottom = 1.0
	var half_width: float = ONBOARDING_HINT_WIDTH * 0.5
	pill.offset_left = -half_width
	pill.offset_right = half_width
	pill.offset_top = -ONBOARDING_HINT_BOTTOM_OFFSET
	pill.offset_bottom = -ONBOARDING_HINT_BOTTOM_OFFSET
	pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pill.custom_minimum_size = Vector2(ONBOARDING_HINT_WIDTH, 0.0)
	pill.add_theme_stylebox_override(
		"panel",
		WarsOfZurnaTheme.panel_box(Color(0.045, 0.062, 0.086, 0.96), Color(0.82, 0.69, 0.43, 0.78), 10, 1, 10, 3.0)
	)
	pill.gui_input.connect(_on_onboarding_hint_gui_input)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 9)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 9)
	pill.add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 8)
	column.add_child(header)
	_onboarding_hint_kicker = Label.new()
	_onboarding_hint_kicker.name = "HintKicker"
	_onboarding_hint_kicker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_onboarding_hint_kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_onboarding_hint_kicker.add_theme_font_override("font", WarsOfZurnaTheme.font(&"kicker"))
	_onboarding_hint_kicker.add_theme_color_override("font_color", Color(0.882, 0.753, 0.49, 0.95))
	WarsOfZurnaTheme.apply_scaled_font(_onboarding_hint_kicker, 11)
	header.add_child(_onboarding_hint_kicker)
	var skip_button := Button.new()
	skip_button.name = "HintDismissButton"
	skip_button.text = "Dismiss (Esc)"
	skip_button.focus_mode = Control.FOCUS_NONE
	skip_button.mouse_filter = Control.MOUSE_FILTER_STOP
	skip_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	WarsOfZurnaTheme.apply_button_role(skip_button, &"GhostButton", 11)
	skip_button.pressed.connect(dismiss_onboarding_hints)
	header.add_child(skip_button)
	_onboarding_hint_label = Label.new()
	_onboarding_hint_label.name = "HintText"
	_onboarding_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_onboarding_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_onboarding_hint_label.add_theme_color_override("font_color", Color(0.945, 0.925, 0.875, 1.0))
	WarsOfZurnaTheme.apply_scaled_font(_onboarding_hint_label, 15)
	column.add_child(_onboarding_hint_label)
	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation", 8)
	column.add_child(footer)
	var interaction := Label.new()
	interaction.name = "HintInteraction"
	interaction.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interaction.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	interaction.text = "Enter or click — next · Esc — dismiss"
	interaction.add_theme_color_override("font_color", Color(0.64, 0.7, 0.76, 0.9))
	WarsOfZurnaTheme.apply_scaled_font(interaction, 11)
	footer.add_child(interaction)
	_onboarding_hint_dots = Label.new()
	_onboarding_hint_dots.name = "HintCounter"
	_onboarding_hint_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_onboarding_hint_dots.add_theme_color_override("font_color", Color(0.925, 0.855, 0.686, 1.0))
	WarsOfZurnaTheme.apply_scaled_font(_onboarding_hint_dots, 11)
	footer.add_child(_onboarding_hint_dots)
	_onboarding_hint_pill = pill
	_onboarding_hint_pill.visible = false
	_root.add_child(pill)


func _refresh_onboarding_hint_view() -> void:
	if _onboarding_hint_pill == null:
		return
	var hints: Array[String] = OnboardingHints.get_hints()
	var count: int = hints.size()
	if not _onboarding_hint_active or _onboarding_hint_index < 0 or _onboarding_hint_index >= count:
		_sync_onboarding_hint_view()
		return
	_onboarding_hint_kicker.text = "FIRST MATCH TIP %d / %d" % [_onboarding_hint_index + 1, count]
	_onboarding_hint_label.text = hints[_onboarding_hint_index]
	_onboarding_hint_dots.text = "%d / %d" % [_onboarding_hint_index + 1, count]
	_sync_onboarding_hint_view()


func _sync_onboarding_hint_view() -> void:
	if _onboarding_hint_pill == null or not is_instance_valid(_onboarding_hint_pill):
		return
	_onboarding_hint_pill.visible = _hud_visible and _onboarding_hint_active and not _input_blocked


func _on_onboarding_hint_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
			advance_onboarding_hint()
			if _onboarding_hint_pill != null:
				_onboarding_hint_pill.accept_event()


func _animate_onboarding_hint_in() -> void:
	if _onboarding_hint_pill == null:
		return
	_kill_onboarding_hint_tween()
	if OnboardingHints.is_reduce_motion_enabled() or not is_inside_tree():
		_onboarding_hint_pill.modulate = Color(1.0, 1.0, 1.0, 1.0)
		return
	_onboarding_hint_pill.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_onboarding_hint_tween = create_tween()
	_onboarding_hint_tween.tween_property(_onboarding_hint_pill, "modulate:a", 1.0, ONBOARDING_HINT_FADE_SECONDS)


func _kill_onboarding_hint_tween() -> void:
	if _onboarding_hint_tween != null and _onboarding_hint_tween.is_valid():
		_onboarding_hint_tween.kill()
	_onboarding_hint_tween = null
