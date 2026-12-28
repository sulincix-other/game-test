class_name SkirmishCommandMenu
extends PanelContainer
## Integrated paged in-match command menu (pass 3e + building tiles): one panel
## docked right of the minimap inside its 216 px band. Paged, no ScrollContainer:
## identity header, icon tabs, 8x2 grid (at least 72x84 tiles that widen or wrap
## their name row so every label shows its full text: 3D building render or 2D
## icon + wrapping name row + cost strip) or 4-row list with wrapping rows,
## pager + status strip. Presentation only: tile presses emit [signal tile_pressed].

signal tile_pressed(action: StringName, id: String)
## Right-click on a tile (or selection row) opens the full-screen inspect page.
signal tile_inspected(action: StringName, tile_id: String)
## Right-click on the identity header (selection card / hero panel) inspects it.
signal header_inspected()
signal tab_selected(tab_id: StringName)
signal focus_pressed()

const MENU_STYLES: Script = preload("res://scripts/presentation/skirmish/skirmish_command_menu_styles.gd")
const TILE_GAP: int = 4
const TILE_ROW_GAP: int = 4
const GRID_COLUMNS: int = 8
const PAGE_ROWS: int = 2
const PAGE_SIZE: int = 16
const LIST_PAGE_SIZE: int = 4
const LIST_ROW_HEIGHT: float = 32.0
const LIST_ROW_FONT_SIZE: int = 11
const HEADER_WIDTH: float = 196.0
const GRID_HEIGHT: float = 172.0
const GRID_MIN_WIDTH: float = 636.0
const DETAIL_MIN_WIDTH: float = 96.0
const BODY_SEPARATION: int = 8
const TOP_BAR_HEIGHT: float = 22.0
const STATUS_ROW_HEIGHT: float = 14.0
const CONTENT_SEPARATION: int = 1
const PANEL_MARGIN_Y: int = 2
const MENU_MARGIN_X: int = 10
const ROW_SEPARATION: int = 10
const SOFT_TEXT := Color(0.729, 0.780, 0.839, 0.96)
const MAIN_TEXT := Color(0.945, 0.925, 0.875, 1.0)
const GOLD_TEXT := Color(0.961, 0.855, 0.612, 1.0)
const MUTED_TEXT := Color(0.62, 0.68, 0.75, 0.92)
const BRASS := Color(0.792, 0.635, 0.353, 1.0)

var _view: Dictionary = {}
var _list_key: String = ""
var _page_index: int = 0
var _page_count: int = 1
var _hovered_tile_id: String = ""
var _tile_data_by_id: Dictionary = {}
var _tile_buttons: Dictionary = {}
var _tile_ids_page: Array[String] = []
var _tiles_signature: String = ""
var _tab_buttons: Dictionary = {}
var _tab_ids: Array[StringName] = []
var _tabs_signature: String = ""
var _styles: Dictionary = {}
var _tile_grid_width: float = GRID_MIN_WIDTH
var _thumbnail_cache: BuildingThumbnailCache = null

var _header: Control = null
var _header_icon: TextureRect = null
var _header_kicker: Label = null
var _header_name: Label = null
var _header_hp_bar: ProgressBar = null
var _header_hp_label: Label = null
var _header_status: Label = null
var _focus_button: Button = null
var _tab_bar: HBoxContainer = null
var _pager_prev: Button = null
var _pager_next: Button = null
var _pager_label: Label = null
var _page_dots: HBoxContainer = null
var _tiles_grid: GridContainer = null
var _text_list: VBoxContainer = null
var _detail_panel: PanelContainer = null
var _detail_title: Label = null
var _detail_costs: HFlowContainer = null
var _detail_state: Label = null
var _detail_hint: Label = null
var _status_icon: TextureRect = null
var _status_bar: ProgressBar = null
var _status_label: Label = null

func _ready() -> void:
	clip_contents = true
	custom_minimum_size = Vector2(0.0, 216.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_styles()
	add_theme_stylebox_override("panel", _styles["panel"])
	_build_ui()
	WarsOfZurnaTheme.bind_text_size_refresh(self)
	resized.connect(_on_menu_resized)
	_apply_view()

func _ensure_styles() -> void:
	if _styles.is_empty():
		_styles = MENU_STYLES.build()

func _make_label(node_name: String, font_size: int, color: Color, _reserved: bool = false) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	WarsOfZurnaTheme.apply_scaled_font(label, font_size)
	label.add_theme_color_override("font_color", color)
	return label

## Labels wrap onto as many lines as the full text needs; nothing is clipped
## with an ellipsis or hidden behind a line cap.
func _enable_wrap(label: Label, _max_lines: int = -1) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.max_lines_visible = -1

func _make_bar(node_name: String, height: float, fill: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.name = node_name
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = 1.0
	bar.custom_minimum_size = Vector2(0.0, height)
	var bg := SkirmishCommandMenuStyles.make_flat(Color(0.035, 0.045, 0.063, 0.95), Color(0.792, 0.635, 0.353, 0.35), 1.0, 3)
	var fg := SkirmishCommandMenuStyles.make_flat(fill, Color(0.0, 0.0, 0.0, 0.0), 0.0, 2)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar

func _make_icon_button(node_name: String, icon_key: StringName, tooltip: String, size: Vector2) -> Button:
	var button := Button.new()
	button.name = node_name
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.tooltip_text = tooltip
	button.icon = SkirmishHudIcons.get_icon(icon_key)
	button.expand_icon = true
	button.custom_minimum_size = size
	button.text = ""
	button.add_theme_stylebox_override("normal", _styles["icon_normal"])
	button.add_theme_stylebox_override("hover", _styles["icon_hover"])
	button.add_theme_stylebox_override("pressed", _styles["icon_pressed"])
	button.add_theme_stylebox_override("disabled", _styles["icon_disabled"])
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button

func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.name = "MenuMargin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", MENU_MARGIN_X)
	margin.add_theme_constant_override("margin_top", PANEL_MARGIN_Y)
	margin.add_theme_constant_override("margin_right", MENU_MARGIN_X)
	margin.add_theme_constant_override("margin_bottom", PANEL_MARGIN_Y)
	add_child(margin)
	var row := HBoxContainer.new()
	row.name = "MenuRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", ROW_SEPARATION)
	margin.add_child(row)
	row.add_child(_build_header())
	row.add_child(_build_content())

func _build_header() -> VBoxContainer:
	var header := VBoxContainer.new()
	header.name = "Header"
	header.custom_minimum_size = Vector2(HEADER_WIDTH, 0.0)
	header.size_flags_vertical = Control.SIZE_EXPAND_FILL
	header.add_theme_constant_override("separation", 3)
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.tooltip_text = "Right-click for full details"
	header.gui_input.connect(_on_header_gui_input)
	_header = header
	var top := HBoxContainer.new()
	top.name = "HeaderTop"
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 8)
	header.add_child(top)
	_header_icon = TextureRect.new()
	_header_icon.name = "HeaderIcon"
	_header_icon.custom_minimum_size = Vector2(46.0, 46.0)
	_header_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_header_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_header_icon)
	var text_column := VBoxContainer.new()
	text_column.name = "HeaderText"
	text_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.add_theme_constant_override("separation", 0)
	top.add_child(text_column)
	_header_kicker = _make_label("HeaderKicker", 9, GOLD_TEXT)
	_enable_wrap(_header_kicker)
	text_column.add_child(_header_kicker)
	_header_name = _make_label("HeaderName", 15, MAIN_TEXT)
	_enable_wrap(_header_name)
	text_column.add_child(_header_name)
	_header_hp_bar = _make_bar("HeaderHPBar", 9.0, Color(0.62, 0.82, 0.42, 1.0))
	header.add_child(_header_hp_bar)
	_header_hp_label = _make_label("HeaderHPLabel", 10, SOFT_TEXT)
	_enable_wrap(_header_hp_label)
	header.add_child(_header_hp_label)
	_header_status = _make_label("HeaderStatus", 10, MUTED_TEXT)
	_enable_wrap(_header_status)
	header.add_child(_header_status)
	var spacer := Control.new()
	spacer.name = "HeaderSpacer"
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var focus_row := HBoxContainer.new()
	focus_row.name = "FocusRow"
	focus_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_row.add_theme_constant_override("separation", 6)
	header.add_child(focus_row)
	_focus_button = _make_icon_button("FocusButton", &"action.focus", "Focus selection (Space)", Vector2(40.0, 28.0))
	_focus_button.pressed.connect(func() -> void: focus_pressed.emit())
	focus_row.add_child(_focus_button)
	return header

func _build_content() -> VBoxContainer:
	var content := VBoxContainer.new()
	content.name = "Content"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", CONTENT_SEPARATION)
	content.add_child(_build_top_bar())
	content.add_child(_build_body())
	content.add_child(_build_status_row())
	return content

func _build_top_bar() -> HBoxContainer:
	var top := HBoxContainer.new()
	top.name = "TopBar"
	top.custom_minimum_size = Vector2(0.0, TOP_BAR_HEIGHT)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 4)
	_tab_bar = HBoxContainer.new()
	_tab_bar.name = "TabBar"
	_tab_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tab_bar.add_theme_constant_override("separation", 4)
	top.add_child(_tab_bar)
	var spacer := Control.new()
	spacer.name = "TopSpacer"
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_pager_prev = _make_icon_button("PagerPrev", &"action.prev", "Previous page", Vector2(24.0, 22.0))
	_pager_prev.pressed.connect(func() -> void: turn_page(-1))
	top.add_child(_pager_prev)
	_page_dots = HBoxContainer.new()
	_page_dots.name = "PageDots"
	_page_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page_dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_page_dots.add_theme_constant_override("separation", 3)
	top.add_child(_page_dots)
	_pager_label = _make_label("PagerLabel", 10, SOFT_TEXT, false)
	_pager_label.custom_minimum_size = Vector2(30.0, 0.0)
	_pager_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_pager_label)
	_pager_next = _make_icon_button("PagerNext", &"action.next", "Next page", Vector2(24.0, 22.0))
	_pager_next.pressed.connect(func() -> void: turn_page(1))
	top.add_child(_pager_next)
	return top

func _build_body() -> HBoxContainer:
	var body := HBoxContainer.new()
	body.name = "Body"
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", BODY_SEPARATION)
	_tiles_grid = GridContainer.new()
	_tiles_grid.name = "TilesGrid"
	_tiles_grid.columns = GRID_COLUMNS
	_tiles_grid.custom_minimum_size = Vector2(GRID_MIN_WIDTH, GRID_HEIGHT)
	_tiles_grid.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_tiles_grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_tiles_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tiles_grid.add_theme_constant_override("h_separation", TILE_GAP)
	_tiles_grid.add_theme_constant_override("v_separation", TILE_ROW_GAP)
	body.add_child(_tiles_grid)
	_text_list = VBoxContainer.new()
	_text_list.name = "TextList"
	_text_list.visible = false
	_text_list.custom_minimum_size = Vector2(0.0, GRID_HEIGHT)
	_text_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text_list.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_text_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_list.add_theme_constant_override("separation", 4)
	body.add_child(_text_list)
	_detail_panel = PanelContainer.new()
	_detail_panel.name = "DetailPanel"
	_detail_panel.custom_minimum_size = Vector2(96.0, 0.0)
	_detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_detail_panel.clip_contents = true
	_detail_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_panel.add_theme_stylebox_override("panel", _styles["detail"])
	body.add_child(_detail_panel)
	var detail_margin := MarginContainer.new()
	detail_margin.name = "DetailMargin"
	detail_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_margin.add_theme_constant_override("margin_left", 5)
	detail_margin.add_theme_constant_override("margin_top", 5)
	detail_margin.add_theme_constant_override("margin_right", 5)
	detail_margin.add_theme_constant_override("margin_bottom", 5)
	_detail_panel.add_child(detail_margin)
	var detail_box := VBoxContainer.new()
	detail_box.name = "DetailBox"
	detail_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_box.add_theme_constant_override("separation", 3)
	detail_margin.add_child(detail_box)
	_detail_title = _make_label("DetailTitle", 12, MAIN_TEXT)
	_enable_wrap(_detail_title, 2)
	detail_box.add_child(_detail_title)
	_detail_costs = HFlowContainer.new()
	_detail_costs.name = "DetailCosts"
	_detail_costs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_costs.add_theme_constant_override("h_separation", 5)
	_detail_costs.add_theme_constant_override("v_separation", 1)
	detail_box.add_child(_detail_costs)
	_detail_state = _make_label("DetailState", 10, GOLD_TEXT)
	_enable_wrap(_detail_state, 2)
	detail_box.add_child(_detail_state)
	_detail_hint = _make_label("DetailHint", 9, MUTED_TEXT)
	_enable_wrap(_detail_hint, 3)
	detail_box.add_child(_detail_hint)
	return body

func _build_status_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "StatusRow"
	row.custom_minimum_size = Vector2(0.0, STATUS_ROW_HEIGHT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	_status_icon = TextureRect.new()
	_status_icon.name = "StatusIcon"
	_status_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_status_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_status_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_status_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_status_icon)
	_status_bar = _make_bar("StatusProgressBar", 10.0, Color(0.82, 0.66, 0.32, 1.0))
	_status_bar.custom_minimum_size = Vector2(150.0, 10.0)
	_status_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_status_bar)
	_status_label = _make_label("StatusLabel", 10, SOFT_TEXT)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(_status_label)
	return row

# --- Public view API ---------------------------------------------------------

## Applies a full menu view (see SkirmishHud._build_command_menu_view). Page
## index resets only when [param list_key] changes; affordability-only refreshes
## keep the current page.
func set_view(view: Dictionary) -> void:
	_view = view
	var next_key: String = str(view.get("list_key", ""))
	if next_key != _list_key:
		_list_key = next_key
		_page_index = 0
		_hovered_tile_id = ""
	var tiles_raw: Variant = view.get("tiles", [])
	var tiles: Array = tiles_raw as Array if tiles_raw is Array else []
	var per_page: int = _per_page()
	_page_count = maxi(1, ceili(float(tiles.size()) / float(per_page)))
	_page_index = clampi(_page_index, 0, _page_count - 1)
	if is_node_ready():
		_apply_view()
func get_view() -> Dictionary:
	return _view
func get_page() -> int:
	return _page_index
func get_page_count() -> int:
	return _page_count
func get_active_tab() -> StringName:
	return StringName(str(_view.get("active_tab", &"")))
func get_context() -> StringName:
	return StringName(str(_view.get("context", &"")))

func turn_page(delta: int) -> bool:
	var next_page: int = clampi(_page_index + delta, 0, _page_count - 1)
	if next_page == _page_index:
		return false
	_page_index = next_page
	_hovered_tile_id = ""
	if is_node_ready():
		_apply_view()
	return true
func get_tile_button(tile_id: String) -> Button:
	return _tile_buttons.get(tile_id) as Button
func get_tile_ids() -> Array[String]:
	return _tile_ids_page.duplicate()
func get_all_tile_ids() -> Array[String]:
	var ids: Array[String] = []
	for key: Variant in _tile_data_by_id.keys():
		ids.append(str(key))
	return ids
func get_tile_tooltip(tile_id: String) -> String:
	if _tile_data_by_id.has(tile_id):
		return str((_tile_data_by_id[tile_id] as Dictionary).get("tooltip", ""))
	return ""


## Raw presentation tile dictionary (id/action/icon_key/cost/state/dim/...).
func get_tile_data(tile_id: String) -> Dictionary:
	if _tile_data_by_id.has(tile_id):
		return (_tile_data_by_id[tile_id] as Dictionary).duplicate(true)
	return {}
func get_tab_button(tab_id: StringName) -> Button:
	return _tab_buttons.get(tab_id) as Button
func get_tab_bar() -> HBoxContainer:
	return _tab_bar

func get_tab_ids() -> Array[StringName]:
	return _tab_ids.duplicate()
func get_pager_prev_button() -> Button:
	return _pager_prev
func get_pager_next_button() -> Button:
	return _pager_next
func get_pager_label() -> Label:
	return _pager_label
func get_page_dots() -> HBoxContainer:
	return _page_dots
func get_header_icon() -> TextureRect:
	return _header_icon
func get_header_kicker_label() -> Label:
	return _header_kicker
func get_header_name_label() -> Label:
	return _header_name
func get_header_hp_bar() -> ProgressBar:
	return _header_hp_bar
func get_header_hp_label() -> Label:
	return _header_hp_label
func get_header_status_label() -> Label:
	return _header_status
func get_focus_button() -> Button:
	return _focus_button
func get_tiles_grid() -> GridContainer:
	return _tiles_grid
func get_text_list() -> VBoxContainer:
	return _text_list
func get_detail_panel() -> PanelContainer:
	return _detail_panel
func get_detail_title_label() -> Label:
	return _detail_title
func get_detail_state_label() -> Label:
	return _detail_state
func get_detail_hint_label() -> Label:
	return _detail_hint
func get_status_icon() -> TextureRect:
	return _status_icon
func get_status_progress_bar() -> ProgressBar:
	return _status_bar
func get_status_label() -> Label:
	return _status_label

func is_list_mode() -> bool:
	return str(_view.get("mode", "grid")) == "list"

## Grid-tile name row (the label directly beneath the render slot).
func get_tile_name_label(tile_id: String) -> Label:
	var button: Button = get_tile_button(tile_id)
	return button.get_node_or_null(^"NameLabel") as Label if button != null else null

## Grid-tile render slot: cached 3D building thumbnail, or the 2D icon fallback.
func get_tile_render(tile_id: String) -> TextureRect:
	var button: Button = get_tile_button(tile_id)
	return button.get_node_or_null(^"TileRender") as TextureRect if button != null else null
func get_thumbnail_cache() -> BuildingThumbnailCache:
	return _thumbnail_cache

## Binds the building thumbnail cache (3D renders for building tiles + header).
## Safe to call after _ready(); re-applies the current view.
func set_thumbnail_cache(cache: BuildingThumbnailCache) -> void:
	if _thumbnail_cache == cache:
		return
	if _thumbnail_cache != null and is_instance_valid(_thumbnail_cache) and _thumbnail_cache.thumbnail_ready.is_connected(_on_thumbnail_ready):
		_thumbnail_cache.thumbnail_ready.disconnect(_on_thumbnail_ready)
	_thumbnail_cache = cache
	if _thumbnail_cache != null and not _thumbnail_cache.thumbnail_ready.is_connected(_on_thumbnail_ready):
		_thumbnail_cache.thumbnail_ready.connect(_on_thumbnail_ready)
	if is_node_ready():
		_apply_view()

func _per_page() -> int:
	return LIST_PAGE_SIZE if is_list_mode() else PAGE_SIZE

# --- View rendering ----------------------------------------------------------

func _apply_view() -> void:
	if _tiles_grid == null:
		return
	_apply_header()
	_apply_tabs()
	_apply_pager()
	_apply_body()
	_apply_detail()
	_apply_status()

func _apply_header() -> void:
	var header: Dictionary = _view.get("header", {}) as Dictionary
	var icon_key: StringName = StringName(str(header.get("icon_key", &"")))
	_header_icon.texture = _resolve_icon_texture(icon_key) if icon_key != &"" else null
	_header_icon.visible = icon_key != &""
	_header_kicker.text = str(header.get("kicker", ""))
	_header_name.text = str(header.get("name", ""))
	_header_name.tooltip_text = _header_name.text
	var show_hp: bool = bool(header.get("show_hp", false))
	var hp_text: String = str(header.get("hp_text", ""))
	_header_hp_bar.visible = show_hp
	var max_hp: float = float(header.get("hp_max", 0.0))
	_header_hp_bar.value = clampf(float(header.get("hp_current", 0.0)) / max_hp, 0.0, 1.0) if max_hp > 0.0 else 0.0
	_header_hp_label.visible = show_hp or not hp_text.is_empty()
	_header_hp_label.text = hp_text
	_header_hp_label.tooltip_text = hp_text
	_header_status.text = str(header.get("status", ""))
	_header_status.tooltip_text = str(header.get("status_tooltip", _header_status.text))
	_focus_button.visible = bool(header.get("show_focus", false))

func _apply_tabs() -> void:
	var raw_tabs: Variant = _view.get("tabs", [])
	var tabs: Array = raw_tabs as Array if raw_tabs is Array else []
	var ids: Array[StringName] = []
	var parts: Array[String] = []
	for raw_tab: Variant in tabs:
		if not (raw_tab is Dictionary):
			continue
		var tab: Dictionary = raw_tab as Dictionary
		var tab_id: StringName = StringName(str(tab.get("id", &"")))
		if tab_id == &"":
			continue
		ids.append(tab_id)
		parts.append("%s:%s:%s" % [String(tab_id), str(tab.get("icon_key", "")), str(tab.get("tooltip", ""))])
	var signature: String = "|".join(parts)
	if signature != _tabs_signature:
		_tabs_signature = signature
		_clear_children(_tab_bar)
		_tab_buttons.clear()
		_tab_ids = ids.duplicate()
		for raw_tab: Variant in tabs:
			if not (raw_tab is Dictionary):
				continue
			var tab: Dictionary = raw_tab as Dictionary
			var tab_id: StringName = StringName(str(tab.get("id", &"")))
			if tab_id == &"":
				continue
			var icon_key: StringName = StringName(str(tab.get("icon_key", &"action.help")))
			var button: Button = _make_icon_button("Tab_%s" % String(tab_id), icon_key,
				str(tab.get("tooltip", String(tab_id))), Vector2(32.0, 22.0))
			button.pressed.connect(_on_tab_button_pressed.bind(tab_id))
			_tab_bar.add_child(button)
			_tab_buttons[tab_id] = button
	_tab_bar.visible = not _tab_ids.is_empty()
	var active: StringName = get_active_tab()
	for tab_id: StringName in _tab_ids:
		var button: Button = _tab_buttons.get(tab_id) as Button
		if button == null:
			continue
		var is_active: bool = tab_id == active
		button.add_theme_stylebox_override("normal", _styles["tab_active"] if is_active else _styles["icon_normal"])
		button.add_theme_stylebox_override("hover", _styles["tab_active"] if is_active else _styles["tab_hover"])
		button.add_theme_stylebox_override("pressed", _styles["tab_active"])
		button.set_meta(&"tab_active", is_active)

func _apply_pager() -> void:
	var show_pager: bool = not _tab_ids.is_empty() or _page_count > 1
	for control: Control in [_pager_prev, _page_dots, _pager_label, _pager_next]:
		control.visible = show_pager
	_pager_label.text = "%d/%d" % [_page_index + 1, _page_count]
	_pager_prev.disabled = _page_index <= 0
	_pager_next.disabled = _page_index >= _page_count - 1
	_clear_children(_page_dots)
	for index: int in range(_page_count):
		var dot := Panel.new()
		dot.name = "PageDot%d" % index
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.custom_minimum_size = Vector2(7.0, 7.0)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dot_color: Color = GOLD_TEXT if index == _page_index else Color(0.30, 0.36, 0.44, 0.9)
		dot.add_theme_stylebox_override("panel", SkirmishCommandMenuStyles.make_flat(dot_color, Color(0, 0, 0, 0), 0.0, 4))
		_page_dots.add_child(dot)

func _apply_status() -> void:
	var status: Dictionary = _view.get("status", {}) as Dictionary
	var text: String = str(status.get("text", ""))
	var icon_key: StringName = StringName(str(status.get("icon_key", &"")))
	var progress: float = float(status.get("progress", -1.0))
	_status_label.text = text
	_status_label.tooltip_text = str(status.get("tooltip", text))
	_status_icon.visible = icon_key != &""
	if icon_key != &"":
		_status_icon.texture = _resolve_icon_texture(icon_key)
	_status_bar.visible = progress >= 0.0
	if _status_bar.visible:
		_status_bar.value = clampf(progress, 0.0, 1.0)
	var row: Control = _status_label.get_parent() as Control
	row.visible = not text.is_empty() or icon_key != &"" or progress >= 0.0
	var color: Color = MAIN_TEXT if bool(status.get("emphasis", false)) else SOFT_TEXT
	_status_label.add_theme_color_override("font_color", color)

## Width available to the right-hand content column (tabs, grid, detail).
## Capped by the HUD band width (viewport minus minimap and right slot) so the
## panel never inflates its own minimum width past the band while measuring.
func _content_width() -> float:
	var menu_width: float = size.x
	var viewport_width: float = 1600.0
	if is_inside_tree():
		viewport_width = get_viewport_rect().size.x
	var band_width: float = maxf(viewport_width - 302.0, 600.0)
	if menu_width < 100.0 or menu_width > band_width:
		menu_width = band_width
	return maxf(menu_width - float(MENU_MARGIN_X * 2) - HEADER_WIDTH - float(ROW_SEPARATION), 360.0)


## Width available for the tile grid after reserving the hover detail panel.
func _grid_available_width() -> float:
	return maxf(_content_width() - DETAIL_MIN_WIDTH - float(BODY_SEPARATION), GRID_MIN_WIDTH)


func _label_font() -> Font:
	return get_theme_font(&"font", &"Label")


func _on_menu_resized() -> void:
	if not is_node_ready():
		return
	_apply_body()


func _apply_body() -> void:
	var list_mode: bool = is_list_mode()
	_tiles_grid.visible = not list_mode
	_text_list.visible = list_mode
	var raw_tiles: Variant = _view.get("tiles", [])
	var all_tiles: Array = raw_tiles as Array if raw_tiles is Array else []
	_tile_data_by_id.clear()
	for raw_tile: Variant in all_tiles:
		if raw_tile is Dictionary:
			var tile: Dictionary = raw_tile as Dictionary
			_tile_data_by_id[str(tile.get("id", ""))] = tile
	var per_page: int = _per_page()
	var start: int = _page_index * per_page
	var page_tiles: Array[Dictionary] = []
	var ids: Array[String] = []
	for index: int in range(start, mini(start + per_page, all_tiles.size())):
		if all_tiles[index] is Dictionary:
			var tile: Dictionary = all_tiles[index] as Dictionary
			page_tiles.append(tile)
			ids.append(str(tile.get("id", "")))
	var tile_layout: Dictionary = {"tile_width": SkirmishCommandMenuTiles.MIN_TILE_WIDTH, "wrapped": false}
	if not list_mode and not page_tiles.is_empty():
		tile_layout = SkirmishCommandMenuTiles.measure_page_layout(
			page_tiles, _label_font(), _grid_available_width(), GRID_COLUMNS, TILE_GAP
		)
	var tile_width: float = float(tile_layout["tile_width"])
	var wrapped: bool = bool(tile_layout["wrapped"])
	var row_texts: Array[String] = []
	if list_mode:
		for tile: Dictionary in page_tiles:
			row_texts.append(str(tile.get("text", "")))
	var signature: String = "%s|%d|%s|%s|%d|%s|%s" % [
		str(_view.get("context_key", "")), _page_index, "list" if list_mode else "grid", ",".join(ids),
		int(round(tile_width)), "wrap" if wrapped else "single", "\n".join(row_texts),
	]
	if signature != _tiles_signature or (not ids.is_empty() and not _tile_buttons.has(ids[0])):
		_tiles_signature = signature
		_tile_buttons.clear()
		_clear_children(_tiles_grid)
		_clear_children(_text_list)
		_tile_ids_page = ids.duplicate()
		_tile_grid_width = tile_width * float(GRID_COLUMNS) + float(TILE_GAP * (GRID_COLUMNS - 1))
		_tiles_grid.custom_minimum_size = Vector2(_tile_grid_width, GRID_HEIGHT)
		for tile: Dictionary in page_tiles:
			var tile_id: String = str(tile.get("id", ""))
			if list_mode:
				var row: Button = _create_list_row(tile)
				_text_list.add_child(row)
				_tile_buttons[tile_id] = row
			else:
				var button: Button = _create_tile_button(tile, tile_width, wrapped)
				_tiles_grid.add_child(button)
				_tile_buttons[tile_id] = button
	if list_mode:
		for tile: Dictionary in page_tiles:
			_apply_tile_visual(tile)
	else:
		_apply_tile_visuals(page_tiles, tile_width)


func _create_tile_button(tile: Dictionary, tile_width: float, wrapped: bool) -> Button:
	var tile_id: String = str(tile.get("id", ""))
	var size := Vector2(tile_width, SkirmishCommandMenuTiles.TILE_HEIGHT)
	var button: Button = SkirmishCommandMenuTiles.create_tile_button(tile, size, wrapped)
	button.pressed.connect(_on_tile_button_pressed.bind(tile_id))
	button.gui_input.connect(_on_tile_gui_input.bind(tile_id))
	button.mouse_entered.connect(_on_tile_hovered.bind(tile_id))
	button.mouse_exited.connect(_on_tile_unhovered.bind(tile_id))
	return button


func _create_list_row(tile: Dictionary) -> Button:
	var tile_id: String = str(tile.get("id", ""))
	var button := Button.new()
	button.name = "Row_%s" % SkirmishCommandMenuTiles.sanitize_id(tile_id)
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.custom_minimum_size = Vector2(0.0, _list_row_height(tile))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_contents = true
	button.text = ""
	button.add_theme_stylebox_override("normal", _styles["row_normal"])
	button.add_theme_stylebox_override("hover", _styles["row_hover"])
	button.add_theme_stylebox_override("pressed", _styles["row_hover"])
	button.add_theme_stylebox_override("disabled", _styles["row_normal"])
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(_on_tile_button_pressed.bind(tile_id))
	button.gui_input.connect(_on_tile_gui_input.bind(tile_id))
	button.mouse_entered.connect(_on_tile_hovered.bind(tile_id))
	button.mouse_exited.connect(_on_tile_unhovered.bind(tile_id))
	var box := HBoxContainer.new()
	box.name = "RowBox"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.anchor_left = 0.0
	box.anchor_top = 0.0
	box.anchor_right = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 6.0
	box.offset_top = 2.0
	box.offset_right = -8.0
	box.offset_bottom = -2.0
	box.add_theme_constant_override("separation", 7)
	button.add_child(box)
	var key_text: String = str(tile.get("key_text", ""))
	if not key_text.is_empty():
		var key_panel := PanelContainer.new()
		key_panel.name = "KeyCap"
		key_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_panel.custom_minimum_size = Vector2(42.0, 0.0)
		key_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		key_panel.add_theme_stylebox_override("panel", _styles["keycap"])
		var key_label: Label = _make_label("KeyLabel", 10, GOLD_TEXT, false)
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_label.text = key_text
		key_panel.add_child(key_label)
		box.add_child(key_panel)
	var icon_key: StringName = StringName(str(tile.get("icon_key", &"")))
	if icon_key != &"":
		var icon := TextureRect.new()
		icon.name = "RowIcon"
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size = Vector2(20.0, 20.0)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = _resolve_icon_texture(icon_key)
		box.add_child(icon)
	var label: Label = _make_label("RowLabel", LIST_ROW_FONT_SIZE, MAIN_TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = str(tile.get("text", tile.get("name", tile_id)))
	var raw_color: Variant = tile.get("text_color", null)
	if raw_color is Color:
		label.add_theme_color_override("font_color", raw_color as Color)
	box.add_child(label)
	return button

func _list_row_height(tile: Dictionary) -> float:
	return SkirmishCommandMenuTiles.list_row_height(tile, _label_font(), _content_width(), LIST_ROW_HEIGHT, LIST_ROW_FONT_SIZE)


func _apply_tile_visuals(page_tiles: Array[Dictionary], tile_width: float) -> void:
	for tile: Dictionary in page_tiles:
		_apply_tile_visual(tile, tile_width)


func _apply_tile_visual(tile: Dictionary, tile_width: float = 0.0) -> void:
	var tile_id: String = str(tile.get("id", ""))
	var button: Button = _tile_buttons.get(tile_id) as Button
	if button == null:
		return
	var state: String = str(tile.get("state", "normal"))
	var disabled: bool = bool(tile.get("disabled", false))
	var dim: bool = bool(tile.get("dim", false)) or state == "locked"
	button.tooltip_text = str(tile.get("tooltip", ""))
	button.set_meta(&"icon_key", StringName(str(tile.get("icon_key", &""))))
	var raw_meta: Variant = tile.get("meta", null)
	if raw_meta is Dictionary:
		for meta_key: Variant in (raw_meta as Dictionary).keys():
			button.set_meta(StringName(str(meta_key)), (raw_meta as Dictionary)[meta_key])
	if is_list_mode():
		button.disabled = false
		var row_icon: TextureRect = button.get_node_or_null(^"RowIcon") as TextureRect
		var row_icon_key: StringName = StringName(str(tile.get("icon_key", &"")))
		if row_icon != null and row_icon_key != &"":
			row_icon.texture = _resolve_icon_texture(row_icon_key)
		button.modulate = Color(0.62, 0.66, 0.72, 1.0) if dim else Color(1.0, 1.0, 1.0, 1.0)
		return
	var dimmed: bool = (dim or state == "locked") and state != "active" and state != "researched"
	button.disabled = disabled or dimmed
	var render: TextureRect = button.get_node_or_null(^"TileRender") as TextureRect
	if render != null:
		render.texture = _tile_render_texture(tile)
	var name_label: Label = button.get_node_or_null(^"NameLabel") as Label
	if name_label != null:
		name_label.text = SkirmishCommandMenuTiles.tile_name(tile)
	var normal_key: String = "tile_normal"
	if state == "active":
		normal_key = "tile_active"
	elif state == "researched":
		normal_key = "tile_researched"
	elif state == "selected":
		normal_key = "tile_selected"
	elif dimmed or disabled:
		normal_key = "tile_disabled"
	if SkirmishCommandMenuTiles.is_upgrade_tile(tile):
		var up_styles: Dictionary = SkirmishCommandMenuTiles.upgrade_styleboxes(normal_key)
		button.add_theme_stylebox_override("normal", up_styles["normal"])
		button.add_theme_stylebox_override("hover", up_styles["hover"])
		button.add_theme_stylebox_override("pressed", up_styles["pressed"])
		button.add_theme_stylebox_override("disabled", up_styles["disabled"])
	else:
		button.add_theme_stylebox_override("normal", _styles[normal_key])
		button.add_theme_stylebox_override("hover", _styles[normal_key] if normal_key != "tile_normal" else _styles["tile_hover"])
		button.add_theme_stylebox_override("pressed", _styles["tile_pressed"])
		button.add_theme_stylebox_override("disabled", _styles[normal_key])
	button.modulate = Color(0.60, 0.63, 0.68, 1.0) if dimmed else Color(1.0, 1.0, 1.0, 1.0)
	var lock_icon: TextureRect = button.get_node_or_null(^"LockIcon") as TextureRect
	if lock_icon != null:
		lock_icon.visible = dimmed
	var strip: HFlowContainer = button.get_node_or_null(^"CostStrip") as HFlowContainer
	var raw_cost: Variant = tile.get("cost", {})
	var strip_width: float = maxf((tile_width if tile_width > 0.0 else SkirmishCommandMenuTiles.MIN_TILE_WIDTH) - 4.0, 20.0)
	SkirmishCommandMenuTiles.fill_cost_strip(strip, raw_cost as Dictionary if raw_cost is Dictionary else {}, _label_font(), strip_width)
	var badge: Label = button.get_node_or_null(^"BadgeLabel") as Label
	if badge != null:
		badge.text = str(tile.get("badge", ""))
		badge.visible = not badge.text.is_empty()
		var badge_color: Color = GOLD_TEXT
		if state == "researched":
			badge_color = Color(0.56, 0.90, 0.55, 1.0)
		elif state == "active":
			badge_color = Color(0.55, 0.92, 0.70, 1.0)
		badge.add_theme_color_override("font_color", badge_color)
	if SkirmishCommandMenuTiles.is_upgrade_tile(tile):
		# The state badge (progress %, researched check) takes the top row;
		# fade the UPGRADE tag pill so the two never overlap.
		var badge_shown: bool = badge != null and badge.visible
		var up_tag: Label = button.get_node_or_null(^"UpgradeTag") as Label
		if up_tag != null:
			up_tag.visible = not badge_shown
		var up_decor: Control = button.get_node_or_null(^"UpgradeDecor") as Control
		if up_decor != null and up_decor.has_method("set_tag_visible"):
			up_decor.call("set_tag_visible", not badge_shown)
	var bar: ProgressBar = button.get_node_or_null(^"MiniBar") as ProgressBar
	if bar != null:
		var progress: float = float(tile.get("progress", -1.0))
		bar.visible = progress >= 0.0
		if bar.visible:
			bar.value = clampf(progress, 0.0, 1.0)

## Icon-key texture: cached 3D thumbnail for any icon category (deferring a
## capture when possible), else the 2D [SkirmishHudIcons] glyph.
func _resolve_icon_texture(icon_key: StringName) -> Texture2D:
	if icon_key == &"":
		return null
	if _thumbnail_cache != null:
		var thumbnail: Texture2D = _thumbnail_cache.get_texture(icon_key, _building_definition(icon_key))
		if thumbnail != null:
			return thumbnail
	return SkirmishHudIcons.get_icon(icon_key)

## Tile render slot texture: every tile category prefers its cached 3D
## thumbnail (building/unit models or icon props) and falls back to the 2D icon.
func _tile_render_texture(tile: Dictionary) -> Texture2D:
	var icon_key: StringName = StringName(str(tile.get("icon_key", &"generic")))
	var source_key: StringName = StringName(str(tile.get("building_id", &"")))
	if source_key == &"":
		source_key = icon_key
	if source_key != &"" and _thumbnail_cache != null:
		var thumbnail: Texture2D = _thumbnail_cache.get_texture(source_key, _building_definition(source_key))
		if thumbnail != null:
			return thumbnail
	return SkirmishHudIcons.get_icon(icon_key)

func _building_definition(item_id: StringName) -> BuildingDefinition:
	if item_id == &"" or not String(item_id).begins_with("building."):
		return null
	return SkirmishContentRegistry.get_building_definition(item_id)

func _on_thumbnail_ready(_building_id: StringName) -> void:
	if not is_node_ready() or not visible:
		return
	_apply_header()
	_apply_status()
	for tile_id: String in _tile_ids_page:
		if _tile_data_by_id.has(tile_id):
			_apply_tile_visual(_tile_data_by_id[tile_id] as Dictionary, _current_tile_width())

func _current_tile_width() -> float:
	return SkirmishCommandMenuTiles.tile_width_for_grid(_tiles_grid.custom_minimum_size.x, GRID_COLUMNS, TILE_GAP)


func _apply_detail() -> void:
	if _detail_panel == null:
		return
	if is_list_mode():
		_detail_panel.visible = false
		return
	_detail_panel.visible = true
	var detail: Dictionary = _view.get("detail", {}) as Dictionary
	var title_text: String = str(detail.get("title", ""))
	var raw_cost: Variant = detail.get("cost", {})
	var cost: Dictionary = raw_cost as Dictionary if raw_cost is Dictionary else {}
	var state_text: String = str(detail.get("state", ""))
	var hint_text: String = str(detail.get("hint", ""))
	if not _hovered_tile_id.is_empty() and _tile_data_by_id.has(_hovered_tile_id):
		var tile: Dictionary = _tile_data_by_id[_hovered_tile_id] as Dictionary
		title_text = str(tile.get("name", tile.get("id", "")))
		var tile_cost: Variant = tile.get("cost", {})
		cost = tile_cost as Dictionary if tile_cost is Dictionary else {}
		state_text = str(tile.get("state_text", ""))
		hint_text = str(tile.get("hint", ""))
	_detail_title.text = title_text
	_detail_title.tooltip_text = title_text
	SkirmishCommandMenuTiles.fill_detail_costs(_detail_costs, cost)
	_detail_state.text = state_text
	_detail_state.tooltip_text = state_text
	_detail_hint.text = hint_text
	_detail_hint.tooltip_text = hint_text

func _on_tile_button_pressed(tile_id: String) -> void:
	if not _tile_data_by_id.has(tile_id):
		return
	var tile: Dictionary = _tile_data_by_id[tile_id] as Dictionary
	if bool(tile.get("disabled", false)) or bool(tile.get("dim", false)):
		return
	var action: StringName = StringName(str(tile.get("action", &"")))
	if action == &"":
		return
	tile_pressed.emit(action, tile_id)

func _on_tile_gui_input(event: InputEvent, tile_id: String) -> void:
	if not SkirmishCommandMenuTiles.consume_inspect_click(event, _tile_buttons.get(tile_id) as Control):
		return
	var action: StringName = &""
	if _tile_data_by_id.has(tile_id):
		action = StringName(str((_tile_data_by_id[tile_id] as Dictionary).get("action", &"")))
	tile_inspected.emit(action, tile_id)


func _on_header_gui_input(event: InputEvent) -> void:
	if SkirmishCommandMenuTiles.consume_inspect_click(event, _header):
		header_inspected.emit()


## Identity header panel (selection card / hero status / building card).
func get_header_panel() -> Control:
	return _header


func _on_tab_button_pressed(tab_id: StringName) -> void:
	tab_selected.emit(tab_id)

func _on_tile_hovered(tile_id: String) -> void:
	_hovered_tile_id = tile_id
	_apply_detail()

func _on_tile_unhovered(tile_id: String) -> void:
	if _hovered_tile_id == tile_id:
		_hovered_tile_id = ""
		_apply_detail()

func _clear_children(node: Node) -> void:
	if node == null:
		return
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()
