class_name SkirmishCommandMenu
extends PanelContainer
## Integrated side-by-side command menu (framed sections): one panel docked
## right of the minimap inside its 216 px band. Former tabs render as framed
## HUD sections next to each other, each with its own title header, prominent
## page indicator (arrows + bold page pill + dots) and paged 2-row grid or
## 4-row list body. No ScrollContainer. Presentation only: tile presses emit
## [signal tile_pressed].

signal tile_pressed(action: StringName, id: String)
## Right-click on a tile (or selection row) opens the full-screen inspect page.
signal tile_inspected(action: StringName, tile_id: String)
## Right-click on the identity header (selection card / hero panel) inspects it.
signal header_inspected()
signal tab_selected(tab_id: StringName)
signal focus_pressed()

const MENU_STYLES: Script = preload("res://scripts/presentation/skirmish/skirmish_command_menu_styles.gd")
const HEADER_WIDTH: float = 196.0
const MENU_MARGIN_X: int = 10
const PANEL_MARGIN_Y: int = 2
const ROW_SEPARATION: int = 10
const CONTENT_SEPARATION: int = 1
const STATUS_ROW_HEIGHT: float = 14.0
const MINIMAP_BAND_RESERVED: float = 250.0
const SOFT_TEXT := Color(0.855, 0.800, 0.686, 0.97)
const MAIN_TEXT := Color(0.957, 0.933, 0.878, 1.0)
const GOLD_TEXT := Color(0.969, 0.878, 0.639, 1.0)
const MUTED_TEXT := Color(0.741, 0.686, 0.584, 0.95)

var _view: Dictionary = {}
var _hovered_tile_id: String = ""
var _tile_data_by_id: Dictionary = {}
var _tile_buttons: Dictionary = {}
var _tile_ids_page: Array[String] = []
var _styles: Dictionary = {}
var _thumbnail_cache: BuildingThumbnailCache = null
var _section_panels: Dictionary = {}
var _section_pages: Dictionary = {}
var _section_list_keys: Dictionary = {}
var _sections_signature: String = ""
var _focus_section_id: StringName = &""
var _applying_sections: bool = false
var _detail_signature: String = ""

var _header: Control = null
var _header_icon: TextureRect = null
var _header_kicker: Label = null
var _header_name: Label = null
var _header_hp_bar: ProgressBar = null
var _header_hp_label: Label = null
var _header_status: Label = null
var _focus_button: Button = null
var _sections_row: HBoxContainer = null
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
	HudThemeFrameOverlay.attach(self, Color(HudThemeTokens.GOLD_SOFT.r, HudThemeTokens.GOLD_SOFT.g, HudThemeTokens.GOLD_SOFT.b, 0.56), 5, true)
	WarsOfZurnaTheme.bind_text_size_refresh(self)
	resized.connect(_on_menu_resized)
	_apply_view()


func _ensure_styles() -> void:
	if _styles.is_empty():
		_styles = MENU_STYLES.build()


func _make_label(node_name: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	WarsOfZurnaTheme.apply_scaled_font(label, font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _enable_wrap(label: Label, max_lines: int = -1) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.max_lines_visible = max_lines


func _make_bar(node_name: String, height: float, fill: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.name = node_name
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = 1.0
	bar.custom_minimum_size = Vector2(0.0, height)
	var bg: StyleBoxFlat = HudThemeTokens.bar_track_box()
	var fg: StyleBoxFlat = HudThemeTokens.bar_fill_box(fill, 2)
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
	HudThemeFrameOverlay.attach(button, Color(HudThemeTokens.GOLD_SOFT.r, HudThemeTokens.GOLD_SOFT.g, HudThemeTokens.GOLD_SOFT.b, 0.58), 3, false)
	HudThemeMotion.attach(button)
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
	_build_compat_detail()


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
	_sections_row = HBoxContainer.new()
	_sections_row.name = "SectionsRow"
	_sections_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_sections_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sections_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sections_row.add_theme_constant_override("separation", int(SkirmishCommandSectionPanel.SECTION_GAP))
	content.add_child(_sections_row)
	content.add_child(_build_status_row())
	return content


func _build_status_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "StatusRow"
	row.custom_minimum_size = Vector2(0.0, STATUS_ROW_HEIGHT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	_status_icon = TextureRect.new()
	_status_icon.name = "StatusIcon"
	_status_icon.custom_minimum_size = Vector2(13.0, 13.0)
	_status_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_status_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_status_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_status_icon)
	_status_bar = _make_bar("StatusProgressBar", 9.0, Color(0.82, 0.66, 0.32, 1.0))
	_status_bar.custom_minimum_size = Vector2(150.0, 9.0)
	_status_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_status_bar)
	_status_label = _make_label("StatusLabel", 10, SOFT_TEXT)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(_status_label)
	return row


## Hidden legacy detail labels kept in sync with hover state for callers/tests
## that still query hover details (section tooltips cover the visible UI now).
func _build_compat_detail() -> void:
	_detail_panel = PanelContainer.new()
	_detail_panel.name = "DetailPanel"
	_detail_panel.visible = false
	_detail_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_detail_panel)
	var box := VBoxContainer.new()
	box.name = "DetailBox"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_panel.add_child(box)
	_detail_title = _make_label("DetailTitle", 12, MAIN_TEXT)
	box.add_child(_detail_title)
	_detail_costs = HFlowContainer.new()
	_detail_costs.name = "DetailCosts"
	_detail_costs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_detail_costs)
	_detail_state = _make_label("DetailState", 10, GOLD_TEXT)
	box.add_child(_detail_state)
	_detail_hint = _make_label("DetailHint", 9, MUTED_TEXT)
	box.add_child(_detail_hint)


# --- Public view API ---------------------------------------------------------

func set_view(view: Dictionary) -> void:
	_view = view
	if is_node_ready():
		_apply_view()


func get_view() -> Dictionary:
	return _view


func get_page() -> int:
	var panel: SkirmishCommandSectionPanel = _focused_panel()
	return panel.page_index if panel != null else 0


func get_page_count() -> int:
	var panel: SkirmishCommandSectionPanel = _focused_panel()
	return panel.page_count if panel != null else 1


func get_active_tab() -> StringName:
	var active: StringName = StringName(str(_view.get("active_tab", &"")))
	if active != &"":
		return active
	return _focus_section_id if _focus_section_id != &"main" else &""


func get_context() -> StringName:
	return StringName(str(_view.get("context", &"")))


func turn_page(delta: int) -> bool:
	return _turn_section_page(_focus_section_id, delta)


func get_tile_button(tile_id: String) -> Button:
	return _tile_buttons.get(tile_id) as Button


func get_tile_ids() -> Array[String]:
	var panel: SkirmishCommandSectionPanel = _focused_panel()
	if panel == null:
		return []
	return panel.get_tile_ids()


func get_all_tile_ids() -> Array[String]:
	var panel: SkirmishCommandSectionPanel = _focused_panel()
	if panel == null:
		return []
	return panel.get_all_tile_ids()


func get_tile_tooltip(tile_id: String) -> String:
	if _tile_data_by_id.has(tile_id):
		return str((_tile_data_by_id[tile_id] as Dictionary).get("tooltip", ""))
	return ""


func get_tile_data(tile_id: String) -> Dictionary:
	if _tile_data_by_id.has(tile_id):
		return (_tile_data_by_id[tile_id] as Dictionary).duplicate(true)
	return {}


func get_tab_button(tab_id: StringName) -> Button:
	var panel: SkirmishCommandSectionPanel = _section_panels.get(tab_id) as SkirmishCommandSectionPanel
	return panel.header_button if panel != null else null


func get_tab_bar() -> HBoxContainer:
	return _sections_row


func get_tab_ids() -> Array[StringName]:
	var raw_tabs: Variant = _view.get("tabs", [])
	var ids: Array[StringName] = []
	if raw_tabs is Array:
		for raw_tab: Variant in raw_tabs as Array:
			if raw_tab is Dictionary:
				var tab_id: StringName = StringName(str((raw_tab as Dictionary).get("id", &"")))
				if tab_id != &"":
					ids.append(tab_id)
	return ids


func get_pager_prev_button() -> Button:
	var panel: SkirmishCommandSectionPanel = _focused_panel()
	return panel.pager_prev if panel != null else null


func get_pager_next_button() -> Button:
	var panel: SkirmishCommandSectionPanel = _focused_panel()
	return panel.pager_next if panel != null else null


func get_pager_label() -> Label:
	var panel: SkirmishCommandSectionPanel = _focused_panel()
	return panel.pager_label if panel != null else null


func get_page_dots() -> HBoxContainer:
	var panel: SkirmishCommandSectionPanel = _focused_panel()
	return panel.page_dots if panel != null else null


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
	var panel: SkirmishCommandSectionPanel = _focused_panel()
	return panel.grid if panel != null else null


func get_text_list() -> VBoxContainer:
	var panel: SkirmishCommandSectionPanel = _focused_panel()
	return panel.text_list if panel != null else null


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


func get_tile_name_label(tile_id: String) -> Label:
	var button: Button = get_tile_button(tile_id)
	return button.get_node_or_null(^"NameLabel") as Label if button != null else null


func get_tile_render(tile_id: String) -> TextureRect:
	var button: Button = get_tile_button(tile_id)
	return button.get_node_or_null(^"TileRender") as TextureRect if button != null else null


func get_thumbnail_cache() -> BuildingThumbnailCache:
	return _thumbnail_cache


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


func get_header_panel() -> Control:
	return _header


func _focused_panel() -> SkirmishCommandSectionPanel:
	return _section_panels.get(_focus_section_id) as SkirmishCommandSectionPanel


func _label_font() -> Font:
	return get_theme_font(&"font", &"Label")


# --- View rendering ----------------------------------------------------------

func _apply_view() -> void:
	if _sections_row == null:
		return
	_apply_header()
	_apply_sections()
	_apply_status()
	_apply_compat_detail()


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


func _collect_sections() -> Array[Dictionary]:
	var sections: Array[Dictionary] = []
	var raw: Variant = _view.get("sections", [])
	if raw is Array and not (raw as Array).is_empty():
		for item: Variant in raw as Array:
			if item is Dictionary:
				sections.append(item as Dictionary)
	if sections.is_empty():
		sections.append(_fallback_section())
	return sections


func _fallback_section() -> Dictionary:
	var context: StringName = get_context()
	var title: String = "Details"
	var icon_key: StringName = &"action.help"
	match context:
		&"log":
			title = "Combat Log"
			icon_key = &"action.log"
		&"controls":
			title = "Controls"
			icon_key = &"action.help"
		&"building_progress":
			title = "Construction"
		_:
			var header: Dictionary = _view.get("header", {}) as Dictionary
			var raw_icon: StringName = StringName(str(header.get("icon_key", &"")))
			if raw_icon != &"":
				icon_key = raw_icon
	var raw_tiles: Variant = _view.get("tiles", [])
	var tiles: Array = raw_tiles as Array if raw_tiles is Array else []
	return {
		"id": &"main", "title": title, "icon_key": icon_key, "has_tab": false,
		"mode": str(_view.get("mode", "grid")), "tiles": tiles,
		"list_key": str(_view.get("list_key", "")),
		"detail": _view.get("detail", {}), "status": _view.get("status", {}),
	}


func _section_exists(sections: Array[Dictionary], section_id: StringName) -> bool:
	if section_id == &"":
		return false
	for section: Dictionary in sections:
		if StringName(str(section.get("id", &""))) == section_id:
			return true
	return false


func _rebuild_section_panels(sections: Array[Dictionary]) -> void:
	for child: Node in _sections_row.get_children():
		_sections_row.remove_child(child)
		child.queue_free()
	_section_panels.clear()
	for section: Dictionary in sections:
		var section_id: StringName = StringName(str(section.get("id", &"")))
		var panel := SkirmishCommandSectionPanel.new()
		panel.name = "Section_%s" % (String(section_id) if section_id != &"" else "main")
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_sections_row.add_child(panel)
		panel.configure(_styles, _label_font(), Callable(self, "_resolve_icon_texture"), Callable(self, "_tile_render_texture"))
		_decorate_section_panel(panel)
		panel.focus_requested.connect(_on_section_focus_requested)
		panel.page_step_requested.connect(_on_section_page_step)
		panel.tile_pressed.connect(_on_tile_button_pressed)
		panel.tile_inspected.connect(_on_tile_inspected)
		panel.tile_hovered.connect(_on_tile_hovered)
		panel.tile_unhovered.connect(_on_tile_unhovered)
		_section_panels[section_id] = panel


func _decorate_section_panel(panel: SkirmishCommandSectionPanel) -> void:
	if panel == null:
		return
	var accent: Color = Color(HudThemeTokens.GOLD_SOFT.r, HudThemeTokens.GOLD_SOFT.g, HudThemeTokens.GOLD_SOFT.b, 0.50)
	if panel.header_button != null:
		HudThemeFrameOverlay.attach(panel.header_button, accent, 3, false)
		HudThemeMotion.attach(panel.header_button, 1.015, 0.985)
	for pager: Button in [panel.pager_prev, panel.pager_next]:
		if pager != null:
			HudThemeMotion.attach(pager, 1.03, 0.97)


func _apply_sections() -> void:
	if _sections_row == null or _applying_sections:
		return
	_applying_sections = true
	var sections: Array[Dictionary] = _collect_sections()
	var active_candidate: StringName = StringName(str(_view.get("active_tab", &"")))
	if _section_exists(sections, active_candidate):
		_focus_section_id = active_candidate
	else:
		_focus_section_id = StringName(str(sections[0].get("id", &"main")))
	var signature_parts: Array[String] = []
	for section: Dictionary in sections:
		signature_parts.append("%s|%s|%s|%s|%s" % [
			str(section.get("id", "")), str(section.get("title", "")),
			str(section.get("icon_key", "")), str(section.get("has_tab", false)),
			str(section.get("mode", "grid")),
		])
	var signature: String = "||".join(signature_parts)
	if signature != _sections_signature:
		_sections_signature = signature
		_rebuild_section_panels(sections)
	var plan: Dictionary = SkirmishCommandSectionPanel.plan_layout(sections, _content_width())
	var items: Dictionary = plan.get("items", {}) as Dictionary
	_tile_data_by_id.clear()
	_tile_buttons.clear()
	for section: Dictionary in sections:
		var section_id: StringName = StringName(str(section.get("id", &"")))
		var panel: SkirmishCommandSectionPanel = _section_panels.get(section_id) as SkirmishCommandSectionPanel
		if panel == null:
			continue
		var list_key: String = str(section.get("list_key", ""))
		if not _section_list_keys.has(section_id) or str(_section_list_keys[section_id]) != list_key:
			_section_list_keys[section_id] = list_key
			_section_pages[section_id] = 0
		var layout: Dictionary = items.get(section_id, {}) as Dictionary
		panel.apply_section(section, layout, int(_section_pages.get(section_id, 0)))
		panel.set_focused(section_id == _focus_section_id)
		_section_pages[section_id] = panel.page_index
		var raw_tiles: Variant = section.get("tiles", [])
		if raw_tiles is Array:
			for raw_tile: Variant in raw_tiles as Array:
				if raw_tile is Dictionary:
					_tile_data_by_id[str((raw_tile as Dictionary).get("id", ""))] = raw_tile
		for tile_id: String in panel.get_tile_ids():
			_tile_buttons[tile_id] = panel.get_tile_button(tile_id)
	var focused: SkirmishCommandSectionPanel = _focused_panel()
	if focused != null:
		_tile_ids_page = focused.get_tile_ids()
	else:
		_tile_ids_page.clear()
	_applying_sections = false


func _turn_section_page(section_id: StringName, delta: int) -> bool:
	var panel: SkirmishCommandSectionPanel = _section_panels.get(section_id) as SkirmishCommandSectionPanel
	if panel == null:
		return false
	var current: int = int(_section_pages.get(section_id, panel.page_index))
	var next_page: int = clampi(current + delta, 0, maxi(panel.page_count - 1, 0))
	if next_page == current:
		return false
	_section_pages[section_id] = next_page
	_hovered_tile_id = ""
	if is_node_ready():
		_apply_sections()
	return true


## Width available to the section row (content column, excluding header).
func _content_width() -> float:
	var menu_width: float = size.x
	var viewport_width: float = 1600.0
	if is_inside_tree():
		viewport_width = get_viewport_rect().size.x
	var expected_width: float = maxf(viewport_width - MINIMAP_BAND_RESERVED, 600.0)
	if menu_width < 100.0 or menu_width > expected_width + 1.0:
		menu_width = expected_width
	return maxf(menu_width - float(MENU_MARGIN_X * 2) - HEADER_WIDTH - float(ROW_SEPARATION), 360.0)


func _on_menu_resized() -> void:
	if not is_node_ready() or _applying_sections:
		return
	_apply_sections()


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


func _apply_compat_detail() -> void:
	if _detail_panel == null:
		return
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
	var detail_sig: String = "%s|%s|%s|%s" % [title_text, str(cost), state_text, hint_text]
	if detail_sig == _detail_signature:
		return
	_detail_signature = detail_sig
	_detail_title.text = title_text
	_detail_title.tooltip_text = title_text
	SkirmishCommandMenuTiles.fill_detail_costs(_detail_costs, cost)
	_detail_state.text = state_text
	_detail_state.tooltip_text = state_text
	_detail_hint.text = hint_text
	_detail_hint.tooltip_text = hint_text


func _on_section_focus_requested(section_id: StringName) -> void:
	tab_selected.emit(section_id)


func _on_section_page_step(section_id: StringName, delta: int) -> void:
	_turn_section_page(section_id, delta)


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


func _on_tile_inspected(tile_id: String) -> void:
	var action: StringName = &""
	if _tile_data_by_id.has(tile_id):
		action = StringName(str((_tile_data_by_id[tile_id] as Dictionary).get("action", &"")))
	tile_inspected.emit(action, tile_id)


func _on_tile_hovered(tile_id: String) -> void:
	_hovered_tile_id = tile_id
	_apply_compat_detail()


func _on_tile_unhovered(tile_id: String) -> void:
	if _hovered_tile_id == tile_id:
		_hovered_tile_id = ""
		_apply_compat_detail()


func _on_header_gui_input(event: InputEvent) -> void:
	if SkirmishCommandMenuTiles.consume_inspect_click(event, _header):
		header_inspected.emit()


func _on_thumbnail_ready(_building_id: StringName) -> void:
	if not is_node_ready() or not visible:
		return
	_apply_header()
	_apply_sections()
	_apply_status()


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
