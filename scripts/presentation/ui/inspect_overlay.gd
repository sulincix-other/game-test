class_name InspectOverlay
extends CanvasLayer
## Full-screen modal inspect page opened by right-clicking HUD command tiles,
## the selection card / hero header or a building card.
##
## Presentation only: renders a page dictionary produced by
## [InspectContentBuilder] over a dimmed full-viewport backdrop. It never
## mutates gameplay state. Esc, the close X, the Close button or the
## `ui_cancel` / `cancel_action` actions close it when [member handle_cancel_input]
## is true. The overlay runs with [constant PROCESS_MODE_ALWAYS] so it stays
## interactive while the HUD pauses the scene tree for it.
##
## Public API: [method open], [method close], [method is_open],
## [method get_page], [method get_page_text], [method set_thumbnail_cache].

signal closed()

const LAYER: int = 46
const VIEWPORT_MARGIN: float = 18.0
const PANEL_MIN_WIDTH: float = 640.0
const PANEL_MIN_HEIGHT: float = 420.0
const TWO_COLUMN_MIN_WIDTH: float = 1040.0
const THUMBNAIL_SIZE: float = 92.0
const ROW_LABEL_WIDTH: float = 132.0
const BACKDROP_COLOR := Color(0.012, 0.02, 0.035, 0.86)
const CARD_BG := Color(0.042, 0.056, 0.078, 0.86)
const CARD_BORDER := Color(0.792, 0.635, 0.353, 0.28)
const PANEL_OUTER_BG := Color(0.02, 0.03, 0.048, 0.97)
const PANEL_OUTER_BORDER := Color(0.78, 0.635, 0.353, 0.55)
const PANEL_INNER_BG := Color(0.058, 0.075, 0.102, 0.98)
const PANEL_INNER_BORDER := Color(0.82, 0.69, 0.43, 0.78)
const LABEL_COLOR := Color(0.78, 0.76, 0.70, 0.96)
const VALUE_COLOR := Color(0.945, 0.925, 0.875, 1.0)
const DETAIL_COLOR := Color(0.69, 0.74, 0.80, 0.96)
const TITLE_COLOR := Color(0.957, 0.867, 0.635, 1.0)
const KICKER_COLOR := Color(0.882, 0.753, 0.49, 0.96)
const SECTION_TITLE_COLOR := Color(0.925, 0.855, 0.686, 1.0)
const CHIP_BG := Color(0.075, 0.096, 0.128, 0.95)
const CHIP_BORDER := Color(0.792, 0.635, 0.353, 0.42)
const TONE_POSITIVE_COLOR := Color(0.66, 0.90, 0.66, 1.0)
const TONE_WARNING_COLOR := Color(1.0, 0.79, 0.56, 1.0)
const TONE_DANGER_COLOR := Color(1.0, 0.62, 0.56, 1.0)
const TONE_MUTED_COLOR := Color(0.62, 0.68, 0.74, 0.96)

## When false the parent handles cancel input itself.
var handle_cancel_input: bool = true

var _open: bool = false
var _built: bool = false
var _page: Dictionary = {}
var _thumbnail_cache: BuildingThumbnailCache = null
var _columns: int = 2

var _root: Control = null
var _backdrop: ColorRect = null
var _panel_border: PanelContainer = null
var _thumbnail_frame: PanelContainer = null
var _thumbnail_rect: TextureRect = null
var _kicker_label: Label = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _summary_label: Label = null
var _close_button: Button = null
var _scroll: ScrollContainer = null
var _content_margin: MarginContainer = null
var _sections_grid: GridContainer = null
var _column: VBoxContainer = null
var _footer: HBoxContainer = null
var _footer_label: Label = null
var _scroll_hint: Label = null
var _done_button: Button = null
var _fit_pending: bool = false
var _last_fit_height: float = -1.0


func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	_ensure_built()
	visible = _open


func _input(event: InputEvent) -> void:
	if not _open or not handle_cancel_input:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("cancel_action"):
		close()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"toggle_help") or event.is_action_pressed(&"toggle_hud"):
		get_viewport().set_input_as_handled()


# --- Public API ---------------------------------------------------------------

## Opens the overlay on [param page] (as produced by [InspectContentBuilder]).
func open(page: Dictionary) -> void:
	_ensure_built()
	_page = page.duplicate(true)
	_open = true
	visible = true
	_apply_responsive_size()
	WarsOfZurnaTheme.refresh_scaled_fonts(_root)
	_render_page()
	var hints: ControllerHintBar = _root.get_node_or_null(ControllerHintBar.NODE_NAME) as ControllerHintBar
	if hints != null:
		hints.sync_with_last_input()
	if _close_button != null and _close_button.is_visible_in_tree():
		_close_button.grab_focus()


## Closes the overlay and emits [signal closed] when it was open.
func close() -> void:
	_ensure_built()
	var was_open: bool = _open
	_open = false
	visible = false
	if was_open:
		if is_inside_tree():
			var viewport: Viewport = get_viewport()
			if viewport != null:
				var focus_owner: Control = viewport.gui_get_focus_owner()
				if focus_owner != null and _root != null and _root.is_ancestor_of(focus_owner):
					focus_owner.release_focus()
		closed.emit()


func is_open() -> bool:
	return _open


func get_page() -> Dictionary:
	return _page.duplicate(true)


## Every text shown by the current page, one entry per line (tests/readers).
func get_page_text() -> String:
	if _page.is_empty():
		return ""
	return InspectContentBuilder.flatten_page_text(_page)


## Current rendered label texts in tree order.
func get_rendered_texts() -> Array[String]:
	var texts: Array[String] = []
	if _root == null:
		return texts
	_collect_label_texts(_root, texts)
	return texts


## Binds the shared HUD thumbnail cache so buildings/abilities can show their
## cached 3D render. Falls back to the 2D [SkirmishHudIcons] glyph otherwise.
func set_thumbnail_cache(cache: BuildingThumbnailCache) -> void:
	if _thumbnail_cache == cache:
		return
	if _thumbnail_cache != null and is_instance_valid(_thumbnail_cache) and _thumbnail_cache.thumbnail_ready.is_connected(_on_thumbnail_ready):
		_thumbnail_cache.thumbnail_ready.disconnect(_on_thumbnail_ready)
	_thumbnail_cache = cache
	if _thumbnail_cache != null and not _thumbnail_cache.thumbnail_ready.is_connected(_on_thumbnail_ready):
		_thumbnail_cache.thumbnail_ready.connect(_on_thumbnail_ready)
	if _open:
		_refresh_thumbnail()


func get_overlay_root() -> Control:
	return _root


func get_backdrop() -> ColorRect:
	return _backdrop


func get_panel() -> PanelContainer:
	return _panel_border


func get_panel_rect() -> Rect2:
	return _panel_border.get_global_rect() if _panel_border != null else Rect2()


func get_close_button() -> Button:
	return _close_button


func get_done_button() -> Button:
	return _done_button


func get_scroll() -> ScrollContainer:
	return _scroll


func get_sections_container() -> GridContainer:
	return _sections_grid


func get_section_cards() -> Array[Control]:
	var cards: Array[Control] = []
	if _sections_grid == null:
		return cards
	for child: Node in _sections_grid.get_children():
		if child is Control and not child.is_queued_for_deletion():
			cards.append(child as Control)
	return cards


func get_section_titles() -> Array[String]:
	var titles: Array[String] = []
	if _sections_grid == null:
		return titles
	for card: Control in get_section_cards():
		var title_label: Label = card.find_child("SectionTitle", true, false) as Label
		if title_label != null:
			titles.append(title_label.text)
	return titles


func get_kicker_label() -> Label:
	return _kicker_label


func get_title_label() -> Label:
	return _title_label


func get_subtitle_label() -> Label:
	return _subtitle_label


func get_summary_label() -> Label:
	return _summary_label


func get_footer_label() -> Label:
	return _footer_label


func get_scroll_hint_label() -> Label:
	return _scroll_hint


func get_thumbnail_rect() -> TextureRect:
	return _thumbnail_rect


func get_thumbnail_frame() -> PanelContainer:
	return _thumbnail_frame


func get_columns() -> int:
	return _columns


# --- UI construction ----------------------------------------------------------

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = WarsOfZurnaTheme.get_theme()
	add_child(_root)
	WarsOfZurnaTheme.bind_text_size_refresh(_root)
	ControllerHintBar.attach(_root, ControllerHintBar.standard_hints())
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.color = BACKDROP_COLOR
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_backdrop)
	var center := CenterContainer.new()
	center.name = "Center"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	_panel_border = PanelContainer.new()
	_panel_border.name = "PanelBorder"
	_panel_border.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel_border.add_theme_stylebox_override(
		"panel", WarsOfZurnaTheme.panel_box(PANEL_OUTER_BG, PANEL_OUTER_BORDER, 14, 1, 26, 8.0)
	)
	center.add_child(_panel_border)
	var border_margin := MarginContainer.new()
	border_margin.name = "BorderMargin"
	border_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "top", "right", "bottom"]:
		border_margin.add_theme_constant_override("margin_%s" % side, 5)
	_panel_border.add_child(border_margin)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_theme_stylebox_override(
		"panel", WarsOfZurnaTheme.panel_box(PANEL_INNER_BG, PANEL_INNER_BORDER, 9)
	)
	border_margin.add_child(panel)
	var panel_margin := MarginContainer.new()
	panel_margin.name = "PanelMargin"
	panel_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_margin.add_theme_constant_override("margin_left", 24)
	panel_margin.add_theme_constant_override("margin_top", 16)
	panel_margin.add_theme_constant_override("margin_right", 24)
	panel_margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(panel_margin)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 10)
	panel_margin.add_child(column)
	_column = column
	column.add_child(_build_header())
	column.add_child(_build_rule("HeaderRule"))
	_summary_label = _make_label("SummaryLabel", 15, VALUE_COLOR)
	_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_summary_label)
	column.add_child(_build_scroll())
	column.add_child(_build_rule("FooterRule"))
	_footer = _build_footer()
	column.add_child(_footer)
	_wire_focus_cycle()
	if not _summary_label.minimum_size_changed.is_connected(_on_content_minimum_changed):
		_summary_label.minimum_size_changed.connect(_on_content_minimum_changed)
	if not _sections_grid.minimum_size_changed.is_connected(_on_content_minimum_changed):
		_sections_grid.minimum_size_changed.connect(_on_content_minimum_changed)
	var viewport: Viewport = get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(_apply_responsive_size):
		viewport.size_changed.connect(_apply_responsive_size)
	var shared_theme: Theme = WarsOfZurnaTheme.get_theme()
	if not shared_theme.changed.is_connected(_on_theme_changed):
		shared_theme.changed.connect(_on_theme_changed)
	_apply_responsive_size()


func _on_theme_changed() -> void:
	if _root != null:
		WarsOfZurnaTheme.refresh_scaled_fonts(_root)
	if _open:
		_last_fit_height = -1.0
		_schedule_fit()


## Autowrap section cards only report their final minimum height after layout;
## refit whenever the measured content changes.
func _on_content_minimum_changed() -> void:
	if _open:
		_last_fit_height = -1.0
		_schedule_fit()


func _build_header() -> HBoxContainer:
	var header := HBoxContainer.new()
	header.name = "Header"
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 16)
	_thumbnail_frame = PanelContainer.new()
	_thumbnail_frame.name = "ThumbnailFrame"
	_thumbnail_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thumbnail_frame.custom_minimum_size = Vector2(THUMBNAIL_SIZE, THUMBNAIL_SIZE)
	_thumbnail_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_thumbnail_frame.add_theme_stylebox_override(
		"panel",
		WarsOfZurnaTheme.panel_box(Color(0.03, 0.045, 0.065, 0.96), Color(0.792, 0.635, 0.353, 0.5), 9)
	)
	header.add_child(_thumbnail_frame)
	var thumb_margin := MarginContainer.new()
	thumb_margin.name = "ThumbMargin"
	thumb_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "top", "right", "bottom"]:
		thumb_margin.add_theme_constant_override("margin_%s" % side, 5)
	_thumbnail_frame.add_child(thumb_margin)
	_thumbnail_rect = TextureRect.new()
	_thumbnail_rect.name = "Thumbnail"
	_thumbnail_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thumbnail_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumbnail_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_thumbnail_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_thumbnail_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_thumbnail_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	thumb_margin.add_child(_thumbnail_rect)
	var title_box := VBoxContainer.new()
	title_box.name = "TitleBox"
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_box.add_theme_constant_override("separation", 1)
	header.add_child(title_box)
	_kicker_label = _make_label("KickerLabel", 12, KICKER_COLOR)
	_kicker_label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"kicker"))
	title_box.add_child(_kicker_label)
	_title_label = _make_label("TitleLabel", 28, TITLE_COLOR)
	_title_label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"hero"))
	title_box.add_child(_title_label)
	_subtitle_label = _make_label("SubtitleLabel", 14, DETAIL_COLOR)
	title_box.add_child(_subtitle_label)
	var actions := VBoxContainer.new()
	actions.name = "HeaderActions"
	actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	actions.add_theme_constant_override("separation", 4)
	header.add_child(actions)
	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "X"
	_close_button.tooltip_text = "Close inspect (Esc)"
	_close_button.focus_mode = Control.FOCUS_ALL
	_close_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_close_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_button.custom_minimum_size = Vector2(42.0, 36.0)
	WarsOfZurnaTheme.apply_button_role(_close_button, &"GhostButton", 16)
	_close_button.add_theme_color_override("font_hover_color", Color(1.0, 0.88, 0.84, 1.0))
	_close_button.pressed.connect(close)
	actions.add_child(_close_button)
	return header


func _build_rule(node_name: String) -> ColorRect:
	var rule := ColorRect.new()
	rule.name = node_name
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.color = Color(0.792, 0.635, 0.353, 0.35)
	return rule


func _build_scroll() -> ScrollContainer:
	_scroll = ScrollContainer.new()
	_scroll.name = "ContentScroll"
	_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.focus_mode = Control.FOCUS_ALL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	_content_margin = MarginContainer.new()
	_content_margin.name = "ContentMargin"
	_content_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_margin.add_theme_constant_override("margin_left", 2)
	_content_margin.add_theme_constant_override("margin_top", 2)
	_content_margin.add_theme_constant_override("margin_right", 12)
	_content_margin.add_theme_constant_override("margin_bottom", 16)
	_scroll.add_child(_content_margin)
	_sections_grid = GridContainer.new()
	_sections_grid.name = "SectionsGrid"
	_sections_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sections_grid.columns = 2
	_sections_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sections_grid.add_theme_constant_override("h_separation", 12)
	_sections_grid.add_theme_constant_override("v_separation", 12)
	_content_margin.add_child(_sections_grid)
	if not _scroll.resized.is_connected(_update_scroll_hint):
		_scroll.resized.connect(_update_scroll_hint)
	var bar: VScrollBar = _scroll.get_v_scroll_bar()
	if bar != null and not bar.value_changed.is_connected(_on_scroll_value_changed):
		bar.value_changed.connect(_on_scroll_value_changed)
	if bar != null and not bar.changed.is_connected(_on_scroll_range_changed):
		bar.changed.connect(_on_scroll_range_changed)
	return _scroll


func _build_footer() -> HBoxContainer:
	var footer := HBoxContainer.new()
	footer.name = "Footer"
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation", 14)
	_footer_label = _make_label("FooterHint", 12, DETAIL_COLOR)
	_footer_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(_footer_label)
	_scroll_hint = _make_label("ScrollHint", 12, KICKER_COLOR)
	_scroll_hint.text = "Scroll for more ▾"
	_scroll_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_scroll_hint.size_flags_horizontal = Control.SIZE_SHRINK_END
	_scroll_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scroll_hint.visible = false
	footer.add_child(_scroll_hint)
	var esc_label := _make_label("EscHint", 12, KICKER_COLOR)
	esc_label.text = "Esc closes"
	esc_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	esc_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	esc_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	esc_label.custom_minimum_size = Vector2(72.0, 0.0)
	footer.add_child(esc_label)
	_done_button = Button.new()
	_done_button.name = "DoneButton"
	_done_button.text = "Close"
	_done_button.tooltip_text = "Close inspect (Esc)"
	_done_button.focus_mode = Control.FOCUS_ALL
	_done_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_done_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_done_button.custom_minimum_size = Vector2(126.0, 38.0)
	_done_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	WarsOfZurnaTheme.apply_button_role(_done_button, &"PrimaryButton", 15)
	_done_button.pressed.connect(close)
	footer.add_child(_done_button)
	return footer


## Fits the panel inside 1600x900 and 1280x720 viewports without clipping.
func _apply_responsive_size() -> void:
	if _panel_border == null:
		return
	var viewport_size := Vector2(1600.0, 900.0)
	if is_inside_tree() and get_viewport() != null:
		viewport_size = get_viewport().get_visible_rect().size
	var width: float = maxf(viewport_size.x - VIEWPORT_MARGIN * 2.0, PANEL_MIN_WIDTH)
	_panel_border.custom_minimum_size = Vector2(width, PANEL_MIN_HEIGHT)
	_columns = 2 if width >= TWO_COLUMN_MIN_WIDTH else 1
	if _sections_grid != null:
		_sections_grid.columns = _columns
		# Leave room for panel margins and the wider always-visible scrollbar.
		_sections_grid.custom_minimum_size.x = maxf(width - 2.0 * 34.0 - 18.0, 320.0)
	_last_fit_height = -1.0
	_schedule_fit()
	_update_scroll_hint.call_deferred()


## Sparse pages (relic, market, tier pages) shrink to their content height
## instead of leaving a large empty bottom; dense pages cap at the viewport and
## scroll inside it. Width always stays full-size for stable reading columns.
func _schedule_fit() -> void:
	if _fit_pending:
		return
	_fit_pending = true
	_fit_panel_height.call_deferred()


func _fit_panel_height() -> void:
	_fit_pending = false
	if _panel_border == null or _column == null or _sections_grid == null or not _open:
		return
	var viewport_size := Vector2(1600.0, 900.0)
	if is_inside_tree() and get_viewport() != null:
		viewport_size = get_viewport().get_visible_rect().size
	var max_height: float = maxf(viewport_size.y - VIEWPORT_MARGIN * 2.0, PANEL_MIN_HEIGHT)
	var width: float = maxf(viewport_size.x - VIEWPORT_MARGIN * 2.0, PANEL_MIN_WIDTH)
	var sections_height: float = maxf(_sections_grid.get_combined_minimum_size().y + 2.0 + 16.0, 64.0)
	var total: float = 0.0
	var visible_children: int = 0
	for child: Node in _column.get_children():
		if not (child is Control):
			continue
		var control: Control = child as Control
		if not control.visible:
			continue
		visible_children += 1
		if control == _scroll:
			total += sections_height
		else:
			total += control.get_combined_minimum_size().y
	total += float(maxi(visible_children - 1, 0)) * 10.0
	# PanelMargin top/bottom (16 + 14) + outer border margin (5 + 5) +
	# outer/inner panel border widths (1 + 1 + 1 + 1).
	total += 16.0 + 14.0 + 10.0 + 4.0
	var target_height: float = clampf(total, PANEL_MIN_HEIGHT, max_height)
	_panel_border.custom_minimum_size = Vector2(width, target_height)
	_update_scroll_hint.call_deferred()
	# Newly added autowrap cards report inflated minimum heights until the first
	# layout pass settles; reschedule until the measured target stabilizes.
	if absf(target_height - _last_fit_height) > 0.5:
		_last_fit_height = target_height
		_schedule_fit()


# --- Rendering ----------------------------------------------------------------

func _render_page() -> void:
	if _sections_grid == null:
		return
	_kicker_label.text = str(_page.get("kicker", "")).strip_edges().to_upper()
	_title_label.text = str(_page.get("title", "")).strip_edges()
	_title_label.tooltip_text = _title_label.text
	_subtitle_label.text = str(_page.get("subtitle", "")).strip_edges()
	_subtitle_label.visible = not _subtitle_label.text.is_empty()
	_summary_label.text = str(_page.get("summary", "")).strip_edges()
	_summary_label.visible = not _summary_label.text.is_empty()
	_footer_label.text = str(_page.get("footer", "")).strip_edges()
	_refresh_thumbnail()
	_clear_children(_sections_grid)
	var raw_sections: Variant = _page.get("sections", [])
	if raw_sections is Array:
		for raw_section: Variant in raw_sections as Array:
			if raw_section is Dictionary:
				var card: Control = _build_section_card(raw_section as Dictionary)
				_sections_grid.add_child(card)
	if _sections_grid.get_child_count() == 0:
		var empty_card: Control = _build_section_card({
			"id": "empty", "title": "NO DETAILS", "note": "",
			"rows": [{"label": "Details", "value": "No further information is available for this entry.", "detail": "", "cost": {}}],
		})
		_sections_grid.add_child(empty_card)
	_last_fit_height = -1.0
	_schedule_fit()
	_update_scroll_hint.call_deferred()


func _on_scroll_value_changed(_value: float) -> void:
	_update_scroll_hint()


func _on_scroll_range_changed() -> void:
	_update_scroll_hint()


## Shows a persistent footer scroll hint (and the scrollbar is always visible)
## whenever the current page overflows its scroll viewport.
func _update_scroll_hint() -> void:
	if _scroll_hint == null or _scroll == null:
		return
	var bar: VScrollBar = _scroll.get_v_scroll_bar()
	if bar == null:
		_scroll_hint.visible = false
		return
	var overflow: float = bar.max_value - _scroll.size.y
	var overflowing: bool = overflow > 2.0
	# Keep SCROLL_MODE_SHOW_ALWAYS for discoverability, but fade the track out
	# when the fitted panel already shows the whole page (nothing to scroll).
	var bar_alpha: float = 1.0 if overflowing else 0.0
	if not is_equal_approx(bar.modulate.a, bar_alpha):
		bar.modulate.a = bar_alpha
	_scroll_hint.visible = overflowing
	if not overflowing:
		return
	var at_bottom: bool = float(_scroll.scroll_vertical) >= overflow - 2.0
	_scroll_hint.text = "End of page" if at_bottom else "Scroll for more ▾"


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _build_section_card(section: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.name = "Section_%s" % str(section.get("id", "section"))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.add_theme_stylebox_override("panel", WarsOfZurnaTheme.panel_box(CARD_BG, CARD_BORDER, 9))
	var margin := MarginContainer.new()
	margin.name = "CardMargin"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	card.add_child(margin)
	var column := VBoxContainer.new()
	column.name = "CardColumn"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 7)
	margin.add_child(column)
	var heading := HBoxContainer.new()
	heading.name = "SectionHeading"
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", 8)
	column.add_child(heading)
	var accent := ColorRect.new()
	accent.name = "SectionAccent"
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	accent.custom_minimum_size = Vector2(3.0, 14.0)
	accent.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accent.color = Color(0.96, 0.78, 0.42, 0.92)
	heading.add_child(accent)
	var title_label := _make_label("SectionTitle", 13, SECTION_TITLE_COLOR)
	title_label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"kicker"))
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.text = str(section.get("title", "")).strip_edges().to_upper()
	heading.add_child(title_label)
	var note: String = str(section.get("note", "")).strip_edges()
	if not note.is_empty():
		var note_label := _make_label("SectionNote", 13, DETAIL_COLOR)
		note_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		note_label.text = note
		column.add_child(note_label)
	var raw_chips: Variant = section.get("chips", [])
	if raw_chips is Array and not (raw_chips as Array).is_empty():
		var chip_flow := HFlowContainer.new()
		chip_flow.name = "SectionChips"
		chip_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip_flow.add_theme_constant_override("h_separation", 6)
		chip_flow.add_theme_constant_override("v_separation", 6)
		for raw_chip: Variant in raw_chips as Array:
			var chip_text: String = str(raw_chip).strip_edges()
			if not chip_text.is_empty():
				chip_flow.add_child(_build_chip(chip_text))
		if chip_flow.get_child_count() > 0:
			column.add_child(chip_flow)
	var raw_rows: Variant = section.get("rows", [])
	if raw_rows is Array:
		for raw_row: Variant in raw_rows as Array:
			if raw_row is Dictionary:
				column.add_child(_build_row(raw_row as Dictionary))
	return card


func _build_chip(text: String) -> Control:
	var chip := PanelContainer.new()
	chip.name = "InspectChip"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var box: StyleBoxFlat = WarsOfZurnaTheme.panel_box(CHIP_BG, CHIP_BORDER, 6, 1)
	box.content_margin_left = 8.0
	box.content_margin_right = 8.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 3.0
	chip.add_theme_stylebox_override("panel", box)
	var label := _make_label("ChipLabel", 12, VALUE_COLOR)
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.add_child(label)
	return chip


func _tone_color(tone: String) -> Color:
	match tone:
		"positive":
			return TONE_POSITIVE_COLOR
		"warning":
			return TONE_WARNING_COLOR
		"danger":
			return TONE_DANGER_COLOR
		"muted":
			return TONE_MUTED_COLOR
	return Color(0.0, 0.0, 0.0, 0.0)


func _build_row(row: Dictionary) -> Control:
	var row_box := VBoxContainer.new()
	row_box.name = "InspectRow"
	row_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_box.add_theme_constant_override("separation", 1)
	var line := HBoxContainer.new()
	line.name = "RowLine"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_theme_constant_override("separation", 8)
	row_box.add_child(line)
	var label := _make_label("RowLabel", 13, LABEL_COLOR)
	label.text = str(row.get("label", ""))
	label.custom_minimum_size = Vector2(ROW_LABEL_WIDTH, 0.0)
	label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"strong"))
	line.add_child(label)
	var value_box := HBoxContainer.new()
	value_box.name = "RowValueBox"
	value_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	value_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_box.add_theme_constant_override("separation", 5)
	line.add_child(value_box)
	var raw_cost: Variant = row.get("cost", {})
	if raw_cost is Dictionary and not (raw_cost as Dictionary).is_empty():
		_append_cost_icons(value_box, raw_cost as Dictionary)
	var value := _make_label("RowValue", 14, VALUE_COLOR)
	value.text = str(row.get("value", ""))
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	value_box.add_child(value)
	var detail_text: String = str(row.get("detail", "")).strip_edges()
	var detail_label: Label = null
	if not detail_text.is_empty():
		detail_label = _make_label("RowDetail", 13, DETAIL_COLOR)
		detail_label.text = detail_text
		detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_box.add_child(detail_label)
	var tone: String = str(row.get("tone", "")).strip_edges()
	var tone_color: Color = _tone_color(tone)
	if tone_color.a > 0.0:
		label.add_theme_color_override("font_color", tone_color.lerp(LABEL_COLOR, 0.30))
		value.add_theme_color_override("font_color", tone_color)
		if detail_label != null:
			detail_label.add_theme_color_override("font_color", tone_color.lerp(DETAIL_COLOR, 0.45))
	return row_box


## Adds small resource glyphs in front of a cost value (wood/stone/gold/food...).
func _append_cost_icons(container: HBoxContainer, cost: Dictionary) -> void:
	if container == null:
		return
	var normalized: Dictionary = InspectContentFormat.normalize_cost(cost)
	for kind: StringName in InspectContentFormat.RESOURCE_ORDER:
		if not normalized.has(kind):
			continue
		var icon_key: StringName = StringName("resource.%s" % String(kind))
		if not SkirmishHudIcons.is_known_key(icon_key):
			continue
		var icon := TextureRect.new()
		icon.name = "CostIcon_%s" % String(kind)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size = Vector2(16.0, 16.0)
		icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = SkirmishHudIcons.get_icon(icon_key)
		container.add_child(icon)


func _refresh_thumbnail() -> void:
	if _thumbnail_rect == null:
		return
	var icon_key: StringName = StringName(str(_page.get("icon_key", &"")))
	var source_key: StringName = StringName(str(_page.get("thumbnail_key", icon_key)))
	if source_key == &"":
		source_key = icon_key
	var texture: Texture2D = null
	if _thumbnail_cache != null and source_key != &"":
		var definition: Variant = null
		if String(source_key).begins_with("building."):
			definition = SkirmishContentRegistry.get_building_definition(source_key)
		texture = _thumbnail_cache.get_texture(source_key, definition)
	if texture == null and icon_key != &"":
		texture = SkirmishHudIcons.get_icon(icon_key)
	if texture == null and source_key != &"":
		texture = SkirmishHudIcons.get_icon(source_key)
	_thumbnail_rect.texture = texture
	_thumbnail_frame.visible = texture != null


## Keeps Tab / D-pad focus cycling inside the overlay: close X -> scroll -> Close.
func _wire_focus_cycle() -> void:
	if _close_button == null or _scroll == null or _done_button == null:
		return
	_close_button.focus_neighbor_bottom = _close_button.get_path_to(_scroll)
	_close_button.focus_neighbor_top = _close_button.get_path_to(_done_button)
	_scroll.focus_neighbor_top = _scroll.get_path_to(_close_button)
	_scroll.focus_neighbor_bottom = _scroll.get_path_to(_done_button)
	_done_button.focus_neighbor_top = _done_button.get_path_to(_scroll)
	_done_button.focus_neighbor_bottom = _done_button.get_path_to(_close_button)


func _on_thumbnail_ready(_building_id: StringName) -> void:
	if _open:
		_refresh_thumbnail()


func _make_label(node_name: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	WarsOfZurnaTheme.apply_scaled_font(label, font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _collect_label_texts(node: Node, texts: Array[String]) -> void:
	if node is Label:
		var text: String = (node as Label).text.strip_edges()
		if not text.is_empty():
			texts.append(text)
	for child: Node in node.get_children():
		_collect_label_texts(child, texts)

