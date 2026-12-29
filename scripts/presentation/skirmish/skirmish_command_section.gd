class_name SkirmishCommandSectionPanel
extends PanelContainer
## One framed HUD command section rendered side by side with its siblings.
## Each frame owns its title header, a prominent page indicator (arrows + bold
## page pill + page dots) and a 2-row grid or list body. Presentation only:
## tile/focus/page interactions are forwarded to [SkirmishCommandMenu].

signal focus_requested(section_id: StringName)
signal page_step_requested(section_id: StringName, delta: int)
signal tile_pressed(tile_id: String)
signal tile_inspected(tile_id: String)
signal tile_hovered(tile_id: String)
signal tile_unhovered(tile_id: String)

const HEADER_HEIGHT: float = 22.0
const BODY_HEIGHT: float = 172.0
const GRID_GAP: int = 4
const GRID_ROWS: int = 2
const LIST_PAGE_SIZE: int = 4
const LIST_ROW_HEIGHT: float = 32.0
const LIST_ROW_FONT_SIZE: int = 11
const LIST_MIN_WIDTH: float = 176.0
const MIN_TILE_WIDTH: float = 76.0
const MAX_TILE_WIDTH: float = 80.0
const MAX_COLUMNS: int = 8
const FRAME_PAD_X: float = 8.0
const SECTION_GAP: float = 6.0
const LIST_CONTENT_INSET: float = 4.0

var section_id: StringName = &""
var title: String = ""
var icon_key: StringName = &""
var mode: String = "grid"
var has_tab: bool = false
var page_index: int = 0
var page_count: int = 1
var columns: int = 1
var tile_width: float = MIN_TILE_WIDTH
var wrapped: bool = false
var grid: GridContainer = null
var text_list: VBoxContainer = null
var header_button: Button = null
var header_title_label: Label = null
var pager_prev: Button = null
var pager_next: Button = null
var pager_pill: PanelContainer = null
var pager_label: Label = null
var page_dots: HBoxContainer = null

var _styles: Dictionary = {}
var _label_font: Font = null
var _icon_resolver: Callable
var _render_resolver: Callable
var _tiles_all: Array[Dictionary] = []
var _tiles_page: Array[Dictionary] = []
var _tile_buttons: Dictionary = {}
var _tile_ids_page: Array[String] = []
var _tiles_signature: String = ""
var _focused: bool = false
var _built: bool = false
var _pager_signature: String = ""
var _pager_box: HBoxContainer = null
var _header_icon: TextureRect = null
var _body: Control = null
var _grid_holder: Control = null
var _list_holder: Control = null
var _cost_overlay: SkirmishCommandMenuCostOverlay = null


## Plans side-by-side widths, columns and tile width for every section so all
## frames fit inside [param available_width]. Wide sections (Build roster) keep
## up to 8 columns while narrow single-action sections shrink to one column.
static func plan_layout(sections: Array[Dictionary], available_width: float) -> Dictionary:
	var count: int = sections.size()
	var result: Dictionary = {"items": {}}
	if count == 0:
		return result
	var usable: float = maxf(available_width - SECTION_GAP * float(count - 1), 120.0)
	var entries: Array[Dictionary] = []
	for raw_section: Dictionary in sections:
		var section_mode: String = str(raw_section.get("mode", "grid"))
		var is_list: bool = section_mode == "list"
		var raw_tiles: Variant = raw_section.get("tiles", [])
		var tile_count: int = (raw_tiles as Array).size() if raw_tiles is Array else 0
		var cols: int = 1
		if not is_list and tile_count > 1:
			cols = mini(MAX_COLUMNS, ceili(float(tile_count) / float(GRID_ROWS)))
		entries.append({
			"id": StringName(str(raw_section.get("id", &""))),
			"list": is_list,
			"cols": cols,
		})
	while _entries_min_width(entries) > usable:
		var widest_index: int = -1
		var widest_width: float = 0.0
		for index: int in range(entries.size()):
			var entry: Dictionary = entries[index] as Dictionary
			if bool(entry["list"]):
				continue
			var cols: int = int(entry["cols"])
			if cols <= 1:
				continue
			var width: float = _grid_width(cols, MIN_TILE_WIDTH)
			if width > widest_width:
				widest_width = width
				widest_index = index
		if widest_index < 0:
			break
		var chosen: Dictionary = entries[widest_index] as Dictionary
		chosen["cols"] = int(chosen["cols"]) - 1
	var base_total: float = _entries_min_width(entries)
	var total_cols: int = 0
	for entry: Dictionary in entries:
		if not bool(entry["list"]):
			total_cols += int(entry["cols"])
	var extra_steps: int = 0
	if total_cols > 0:
		extra_steps = clampi(int(floor(maxf(usable - base_total, 0.0) / float(total_cols))), 0, int(MAX_TILE_WIDTH - MIN_TILE_WIDTH))
	var tile_w: float = MIN_TILE_WIDTH + float(extra_steps)
	var widths: Array[float] = []
	var width_sum: float = 0.0
	for entry: Dictionary in entries:
		var width: float = LIST_MIN_WIDTH if bool(entry["list"]) else _grid_width(int(entry["cols"]), tile_w)
		widths.append(width)
		width_sum += width
	var leftover: float = maxf(usable - width_sum, 0.0)
	var assigned: float = 0.0
	var items: Dictionary = {}
	for index: int in range(entries.size()):
		var entry: Dictionary = entries[index] as Dictionary
		var width: float = widths[index]
		if leftover > 0.0 and width_sum > 0.0:
			var share: float = leftover - assigned if index == entries.size() - 1 else floor(leftover * width / width_sum)
			width += share
			assigned += share
		var section_id_value: StringName = StringName(str(entry.get("id", &"")))
		items[section_id_value] = {
			"columns": int(entry["cols"]),
			"list": bool(entry["list"]),
			"tile_width": tile_w,
			"width": width,
		}
	result["items"] = items
	return result


static func _entries_min_width(entries: Array[Dictionary]) -> float:
	var total: float = 0.0
	for entry: Dictionary in entries:
		total += LIST_MIN_WIDTH if bool(entry["list"]) else _grid_width(int(entry["cols"]), MIN_TILE_WIDTH)
	return total


static func _grid_width(cols: int, tile_w: float) -> float:
	var safe_cols: int = maxi(cols, 1)
	return float(safe_cols) * tile_w + float(GRID_GAP * (safe_cols - 1)) + FRAME_PAD_X


## Builds the frame UI once. Safe to call repeatedly on the same panel.
func configure(styles: Dictionary, font: Font, icon_resolver: Callable, render_resolver: Callable) -> void:
	_styles = styles
	_label_font = font
	_icon_resolver = icon_resolver
	_render_resolver = render_resolver
	if _built:
		return
	_built = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	add_theme_stylebox_override("panel", _styles["section_frame"] as StyleBoxFlat)
	var column := VBoxContainer.new()
	column.name = "SectionColumn"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 1)
	add_child(column)
	var header_row := HBoxContainer.new()
	header_row.name = "SectionHeaderRow"
	header_row.custom_minimum_size = Vector2(0.0, HEADER_HEIGHT)
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 3)
	column.add_child(header_row)
	header_button = Button.new()
	header_button.name = "SectionHeader"
	header_button.focus_mode = Control.FOCUS_NONE
	header_button.custom_minimum_size = Vector2(0.0, HEADER_HEIGHT)
	header_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_button.clip_contents = true
	header_button.text = ""
	header_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	header_button.pressed.connect(_on_header_pressed)
	header_row.add_child(header_button)
	var head_box := HBoxContainer.new()
	head_box.name = "HeaderContent"
	head_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	head_box.offset_left = 4.0
	head_box.offset_right = -4.0
	head_box.offset_top = 1.0
	head_box.offset_bottom = -1.0
	head_box.add_theme_constant_override("separation", 4)
	header_button.add_child(head_box)
	_header_icon = TextureRect.new()
	_header_icon.name = "SectionIcon"
	_header_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_icon.custom_minimum_size = Vector2(14.0, 14.0)
	_header_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head_box.add_child(_header_icon)
	header_title_label = Label.new()
	header_title_label.name = "SectionTitle"
	header_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_title_label.clip_text = true
	header_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	WarsOfZurnaTheme.apply_scaled_font(header_title_label, 11)
	header_title_label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"strong"))
	header_title_label.add_theme_color_override("font_color", Color(0.961, 0.855, 0.612, 1.0))
	head_box.add_child(header_title_label)
	_build_pager(header_row)
	_body = Control.new()
	_body.name = "SectionBody"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.custom_minimum_size = Vector2(0.0, BODY_HEIGHT)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.clip_contents = true
	column.add_child(_body)
	_grid_holder = Control.new()
	_grid_holder.name = "GridHolder"
	_grid_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_body.add_child(_grid_holder)
	grid = GridContainer.new()
	grid.name = "TilesGrid"
	grid.columns = 8
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.set_anchors_preset(Control.PRESET_TOP_LEFT)
	grid.position = Vector2.ZERO
	grid.add_theme_constant_override("h_separation", GRID_GAP)
	grid.add_theme_constant_override("v_separation", GRID_GAP)
	_grid_holder.add_child(grid)
	_list_holder = Control.new()
	_list_holder.name = "ListHolder"
	_list_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_body.add_child(_list_holder)
	text_list = VBoxContainer.new()
	text_list.name = "TextList"
	text_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_list.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text_list.offset_left = LIST_CONTENT_INSET
	text_list.offset_right = -LIST_CONTENT_INSET
	text_list.offset_top = 2.0
	text_list.offset_bottom = -2.0
	text_list.add_theme_constant_override("separation", 4)
	_list_holder.add_child(text_list)
	_list_holder.visible = false
	_cost_overlay = SkirmishCommandMenuCostOverlay.new()
	_cost_overlay.name = "TileCostOverlay"
	_cost_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_cost_overlay)
	_cost_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not _body.resized.is_connected(_cost_overlay.queue_redraw):
		_body.resized.connect(_cost_overlay.queue_redraw)
	if not grid.resized.is_connected(_cost_overlay.queue_redraw):
		grid.resized.connect(_cost_overlay.queue_redraw)


func _build_pager(parent: Control) -> void:
	_pager_box = HBoxContainer.new()
	_pager_box.name = "SectionPager"
	_pager_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pager_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pager_box.add_theme_constant_override("separation", 3)
	parent.add_child(_pager_box)
	pager_prev = _make_pager_button("PagerPrev", "‹", "Previous page", -1)
	_pager_box.add_child(pager_prev)
	pager_pill = PanelContainer.new()
	pager_pill.name = "PagerPill"
	pager_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pager_pill.custom_minimum_size = Vector2(32.0, 20.0)
	pager_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pager_pill.add_theme_stylebox_override("panel", _styles["pager_pill"] as StyleBoxFlat)
	_pager_box.add_child(pager_pill)
	pager_label = Label.new()
	pager_label.name = "PagerLabel"
	pager_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pager_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pager_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	WarsOfZurnaTheme.apply_scaled_font(pager_label, 12)
	pager_label.add_theme_font_override("font", WarsOfZurnaTheme.font(&"strong"))
	pager_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.68, 1.0))
	pager_pill.add_child(pager_label)
	page_dots = HBoxContainer.new()
	page_dots.name = "PageDots"
	page_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page_dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	page_dots.add_theme_constant_override("separation", 2)
	_pager_box.add_child(page_dots)
	pager_next = _make_pager_button("PagerNext", "›", "Next page", 1)
	_pager_box.add_child(pager_next)
	_pager_box.visible = false


func _make_pager_button(node_name: String, glyph: String, tooltip: String, delta: int) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = glyph
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.custom_minimum_size = Vector2(17.0, 20.0)
	button.add_theme_font_override("font", WarsOfZurnaTheme.font(&"strong"))
	button.add_theme_font_size_override("font_size", WarsOfZurnaTheme.scale_font_size(15))
	button.add_theme_color_override("font_color", Color(1.0, 0.91, 0.66, 1.0))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.82, 1.0))
	button.add_theme_color_override("font_disabled_color", Color(0.44, 0.49, 0.56, 0.75))
	button.add_theme_stylebox_override("normal", _styles["pager_button"])
	button.add_theme_stylebox_override("hover", _styles["pager_button_hover"])
	button.add_theme_stylebox_override("pressed", _styles["pager_button_hover"])
	button.add_theme_stylebox_override("disabled", _styles["pager_button_disabled"])
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(func() -> void: page_step_requested.emit(section_id, delta))
	return button


## Applies section data, layout entry and page state. Rebuilds page buttons only
## when their signature changes; visuals refresh on every call (live costs).
func apply_section(section: Dictionary, layout: Dictionary, next_page: int) -> void:
	section_id = StringName(str(section.get("id", &"")))
	title = str(section.get("title", String(section_id).capitalize()))
	icon_key = StringName(str(section.get("icon_key", &"action.help")))
	mode = str(section.get("mode", "grid"))
	has_tab = bool(section.get("has_tab", false))
	columns = maxi(int(layout.get("columns", 1)), 1)
	tile_width = clampf(float(layout.get("tile_width", MIN_TILE_WIDTH)), MIN_TILE_WIDTH, MAX_TILE_WIDTH)
	var width: float = float(layout.get("width", LIST_MIN_WIDTH if mode == "list" else _grid_width(columns, tile_width)))
	custom_minimum_size = Vector2(width, 0.0)
	_apply_header()
	var raw_tiles: Variant = section.get("tiles", [])
	_tiles_all.clear()
	if raw_tiles is Array:
		for raw_tile: Variant in raw_tiles:
			if raw_tile is Dictionary:
				_tiles_all.append(raw_tile as Dictionary)
	var page_size: int = LIST_PAGE_SIZE if mode == "list" else columns * GRID_ROWS
	page_count = maxi(1, ceili(float(_tiles_all.size()) / float(maxi(page_size, 1))))
	page_index = clampi(next_page, 0, page_count - 1)
	_tiles_page.clear()
	var start: int = page_index * page_size
	for index: int in range(start, mini(start + page_size, _tiles_all.size())):
		_tiles_page.append(_tiles_all[index])
	_build_page()
	_apply_page_visuals()
	_refresh_cost_overlay()
	_apply_pager()


func _apply_header() -> void:
	header_title_label.text = title
	header_title_label.tooltip_text = title
	header_button.tooltip_text = title if has_tab else ""
	header_button.mouse_filter = Control.MOUSE_FILTER_STOP if has_tab else Control.MOUSE_FILTER_IGNORE
	if icon_key != &"" and _icon_resolver.is_valid():
		_header_icon.texture = _icon_resolver.call(icon_key) as Texture2D
		_header_icon.visible = _header_icon.texture != null
	else:
		_header_icon.visible = false
	_apply_focus_styles()


func _build_page() -> void:
	var is_list: bool = mode == "list"
	_grid_holder.visible = not is_list
	_list_holder.visible = is_list
	var ids: Array[String] = []
	var row_texts: Array[String] = []
	for tile: Dictionary in _tiles_page:
		ids.append(str(tile.get("id", "")))
		if is_list:
			row_texts.append(str(tile.get("text", tile.get("name", ""))))
	var grid_width: float = float(columns) * tile_width + float(GRID_GAP * (columns - 1))
	var measured: Dictionary = SkirmishCommandMenuTiles.measure_page_layout(
		_tiles_page, _label_font, grid_width, columns, GRID_GAP
	) if not is_list else {"wrapped": false}
	wrapped = bool(measured.get("wrapped", false))
	var signature: String = "%s|%d|%d|%.1f|%s|%s|%s" % [
		mode, page_index, columns, tile_width, "wrap" if wrapped else "single",
		",".join(ids), "\n".join(row_texts),
	]
	if signature == _tiles_signature and (ids.is_empty() or _tile_buttons.has(ids[0])):
		return
	_tiles_signature = signature
	_tile_buttons.clear()
	_tile_ids_page = ids.duplicate()
	SkirmishCommandMenuTiles.clear_children(grid)
	SkirmishCommandMenuTiles.clear_children(text_list)
	if is_list:
		var list_width: float = maxf(custom_minimum_size.x - FRAME_PAD_X - LIST_CONTENT_INSET * 2.0, 120.0)
		for tile: Dictionary in _tiles_page:
			var tile_id: String = str(tile.get("id", ""))
			var row_height: float = SkirmishCommandMenuTiles.list_row_height(
				tile, _label_font, list_width, LIST_ROW_HEIGHT, LIST_ROW_FONT_SIZE
			)
			var row: Button = SkirmishCommandMenuTiles.create_list_row(tile, _styles, row_height)
			_connect_tile_button(row, tile_id)
			text_list.add_child(row)
			_tile_buttons[tile_id] = row
	else:
		grid.columns = columns
		var rows: int = maxi(1, ceili(float(_tiles_page.size()) / float(columns))) if not _tiles_page.is_empty() else 1
		var grid_height: float = float(rows) * SkirmishCommandMenuTiles.TILE_HEIGHT + float(GRID_GAP * (rows - 1))
		grid.custom_minimum_size = Vector2(grid_width, grid_height)
		grid.position = Vector2.ZERO
		grid.size = Vector2(grid_width, grid_height)
		for tile: Dictionary in _tiles_page:
			var tile_id: String = str(tile.get("id", ""))
			var size := Vector2(tile_width, SkirmishCommandMenuTiles.TILE_HEIGHT)
			var button: Button = SkirmishCommandMenuTiles.create_tile_button(tile, size, wrapped)
			_connect_tile_button(button, tile_id)
			grid.add_child(button)
			_tile_buttons[tile_id] = button


func _connect_tile_button(button: Button, tile_id: String) -> void:
	button.pressed.connect(_on_tile_pressed.bind(tile_id))
	button.gui_input.connect(_on_tile_gui_input.bind(tile_id))
	button.mouse_entered.connect(_on_tile_mouse_entered.bind(tile_id))
	button.mouse_exited.connect(_on_tile_mouse_exited.bind(tile_id))


func _on_tile_pressed(tile_id: String) -> void:
	tile_pressed.emit(tile_id)


func _on_tile_gui_input(event: InputEvent, tile_id: String) -> void:
	var button: Control = _tile_buttons.get(tile_id) as Control
	if SkirmishCommandMenuTiles.consume_inspect_click(event, button):
		tile_inspected.emit(tile_id)


func _on_tile_mouse_entered(tile_id: String) -> void:
	tile_hovered.emit(tile_id)


func _on_tile_mouse_exited(tile_id: String) -> void:
	tile_unhovered.emit(tile_id)


func _apply_page_visuals() -> void:
	var is_list: bool = mode == "list"
	for tile: Dictionary in _tiles_page:
		var tile_id: String = str(tile.get("id", ""))
		var button: Button = _tile_buttons.get(tile_id) as Button
		if button == null:
			continue
		var render_texture: Texture2D = null
		if not is_list and _render_resolver.is_valid():
			render_texture = _render_resolver.call(tile) as Texture2D
		SkirmishCommandMenuTiles.apply_tile_visual(
			button, tile, _styles, is_list, tile_width, _label_font,
			render_texture, _icon_resolver
		)


func _refresh_cost_overlay() -> void:
	if _cost_overlay == null:
		return
	var strips: Array[SkirmishCommandMenuCostStrip] = []
	var locks: Array[TextureRect] = []
	for raw_button: Variant in _tile_buttons.values():
		if not (raw_button is Button) or not is_instance_valid(raw_button as Object):
			continue
		var button: Button = raw_button as Button
		var strip: SkirmishCommandMenuCostStrip = button.get_node_or_null(
			^"CostStrip"
		) as SkirmishCommandMenuCostStrip
		if strip != null and strip.visible:
			strips.append(strip)
		var lock_icon: TextureRect = button.get_node_or_null(^"LockIcon") as TextureRect
		if lock_icon != null and lock_icon.visible:
			locks.append(lock_icon)
		for signal_name: StringName in [&"resized", &"item_rect_changed", &"visibility_changed"]:
			if button.has_signal(signal_name) and not button.is_connected(signal_name, _cost_overlay.queue_redraw):
				button.connect(signal_name, _cost_overlay.queue_redraw)
	_cost_overlay.set_strips(strips, locks)


func _apply_pager() -> void:
	var pager_sig: String = "%d|%d" % [page_index, page_count]
	if pager_sig == _pager_signature:
		return
	_pager_signature = pager_sig
	_pager_box.visible = page_count > 1
	if page_dots.get_child_count() != page_count:
		SkirmishCommandMenuTiles.clear_children(page_dots)
		for index: int in range(page_count):
			var dot := Panel.new()
			dot.name = "PageDot%d" % index
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dot.custom_minimum_size = Vector2(8.0, 8.0)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			page_dots.add_child(dot)
	for index: int in range(page_dots.get_child_count()):
		var dot: Panel = page_dots.get_child(index) as Panel
		if dot == null:
			continue
		var active: bool = index == page_index
		var fill: Color = Color(1.0, 0.88, 0.55, 1.0) if active else Color(0.32, 0.38, 0.46, 0.95)
		var border: Color = Color(1.0, 0.96, 0.80, 0.98) if active else Color(0.62, 0.56, 0.42, 0.55)
		var dot_style: StyleBoxFlat = SkirmishCommandMenuStyles.make_flat(fill, border, 1.0, 5)
		if active:
			dot_style.shadow_color = Color(0.98, 0.82, 0.44, 0.45)
			dot_style.shadow_size = 2
		dot.add_theme_stylebox_override("panel", dot_style)
	pager_label.text = "%d/%d" % [page_index + 1, page_count]
	pager_prev.disabled = page_index <= 0
	pager_next.disabled = page_index >= page_count - 1


func _on_header_pressed() -> void:
	if has_tab:
		focus_requested.emit(section_id)


func set_focused(focused: bool) -> void:
	if _focused == focused:
		return
	_focused = focused
	_apply_focus_styles()


func _apply_focus_styles() -> void:
	if not _built:
		return
	add_theme_stylebox_override("panel", _styles["section_frame_active" if _focused else "section_frame"])
	var normal_key: String = "section_header_active" if _focused else "section_header"
	header_button.add_theme_stylebox_override("normal", _styles[normal_key])
	header_button.add_theme_stylebox_override("hover", _styles["section_header_hover"])
	header_button.add_theme_stylebox_override("pressed", _styles["section_header_active"])
	header_button.add_theme_stylebox_override("disabled", _styles[normal_key])
	if header_title_label != null:
		header_title_label.add_theme_color_override(
			"font_color", Color(1.0, 0.94, 0.76, 1.0) if _focused else Color(0.88, 0.83, 0.68, 0.98)
		)


func get_tile_ids() -> Array[String]:
	return _tile_ids_page.duplicate()


func get_all_tile_ids() -> Array[String]:
	var ids: Array[String] = []
	for tile: Dictionary in _tiles_all:
		ids.append(str(tile.get("id", "")))
	return ids


func get_tile_button(tile_id: String) -> Button:
	return _tile_buttons.get(tile_id) as Button
