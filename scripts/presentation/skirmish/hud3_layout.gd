extends RefCounted
## Minimap-band, resource-stack and top-band layout sizing for the HUD.
## Presentation only; mutates host HUD control offsets via _host.

const DEFAULT_BOTTOM_BAND_HEIGHT: float = 216.0
const DEFAULT_BOTTOM_MARGIN: float = 20.0
const BAND_GAP: float = 10.0
const RESOURCE_COLUMN_WIDTH: float = 168.0
const IDLE_BUTTON_HEIGHT: float = 32.0
const IDLE_BUTTON_GAP: float = 6.0
const QUEUE_STRIP_HEIGHT: float = 34.0
const QUEUE_STRIP_GAP: float = 6.0
const TOP_RIGHT_BAR_WIDTH: float = 400.0
const CHAT_PANEL_WIDTH: float = 380.0
const CHAT_PANEL_MIN_HEIGHT: float = 112.0
const CHAT_PANEL_MAX_HEIGHT: float = 240.0
const CHAT_PANEL_BASE_HEIGHT: float = 78.0
const CHAT_PANEL_LINE_HEIGHT: float = 18.0
const CHAT_PANEL_NOTICE_HEIGHT: float = 18.0
const CHAT_PANEL_GAP: float = 8.0

var _host: Variant = null


func _init(host: Variant) -> void:
	_host = host


func viewport_size() -> Vector2:
	if _host.is_node_ready() and _host.get_viewport() != null:
		return _host.get_viewport().get_visible_rect().size
	return Vector2(1600.0, 900.0)


func _fallback_minimap_rect(viewport_size: Vector2) -> Rect2:
	return Rect2(
		Vector2(20.0, viewport_size.y - DEFAULT_BOTTOM_MARGIN - DEFAULT_BOTTOM_BAND_HEIGHT),
		Vector2(200.0, DEFAULT_BOTTOM_BAND_HEIGHT)
	)


func _minimap_rect(viewport_size: Vector2, require_height: bool) -> Rect2:
	if _host.is_node_ready() and _host._minimap != null and _host._minimap.size.x > 0.0:
		if not require_height or _host._minimap.size.y > 0.0:
			return _host._minimap.get_global_rect()
	return _fallback_minimap_rect(viewport_size)


func bottom_band_metrics() -> Dictionary:
	var vp: Vector2 = viewport_size()
	var minimap_rect: Rect2 = _minimap_rect(vp, true)
	return {
		"top": minimap_rect.position.y,
		"bottom": minimap_rect.end.y,
		"height": minimap_rect.size.y,
		"bottom_margin": vp.y - minimap_rect.end.y,
		"left": minimap_rect.position.x,
		"minimap_right": minimap_rect.end.x,
	}


func apply_bottom_band_layout() -> void:
	if not _host.is_node_ready():
		return
	var vp: Vector2 = viewport_size()
	var minimap_rect: Rect2 = _minimap_rect(vp, false)
	var band_height: float = minimap_rect.size.y
	var band_top_offset: float = minimap_rect.position.y - vp.y
	if _host._order_queue_strip != null:
		var strip_left: float = minimap_rect.end.x + BAND_GAP
		var strip_bottom: float = band_top_offset - QUEUE_STRIP_GAP
		_host._order_queue_strip.offset_left = strip_left
		_host._order_queue_strip.offset_right = minf(strip_left + 640.0, vp.x - DEFAULT_BOTTOM_MARGIN)
		_host._order_queue_strip.offset_top = strip_bottom - QUEUE_STRIP_HEIGHT
		_host._order_queue_strip.offset_bottom = strip_bottom
		_host._order_queue_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if _host._command_menu != null:
		var menu_left: float = minimap_rect.end.x + BAND_GAP
		var menu_right: float = vp.x - DEFAULT_BOTTOM_MARGIN
		_host._command_menu.offset_left = menu_left
		_host._command_menu.offset_right = menu_right
		_host._command_menu.offset_top = band_top_offset
		_host._command_menu.offset_bottom = band_top_offset + band_height
		_host._command_menu.custom_minimum_size = Vector2(maxf(menu_right - menu_left, 0.0), band_height)
		if _host._production_queue_strip != null:
			var strip_bottom: float = band_top_offset - QUEUE_STRIP_GAP
			if _host._order_queue_strip != null and _host._order_queue_strip.visible:
				strip_bottom = _host._order_queue_strip.offset_top - 4.0
			_host._production_queue_strip.offset_left = menu_left
			_host._production_queue_strip.offset_right = menu_right
			_host._production_queue_strip.offset_top = strip_bottom - QUEUE_STRIP_HEIGHT
			_host._production_queue_strip.offset_bottom = strip_bottom
			_host._production_queue_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	apply_resource_stack_layout(minimap_rect, vp)
	_host._apply_territory_panel_layout()
	apply_top_band_layout()


func apply_resource_stack_layout(minimap_rect: Rect2, viewport_size_now: Vector2) -> void:
	if _host._resource_column == null or _host._idle_workers_button == null:
		return
	var column_left: float = minimap_rect.position.x
	var column_right: float = column_left + RESOURCE_COLUMN_WIDTH
	var stack_bottom: float = minimap_rect.position.y - BAND_GAP
	var idle_top: float = stack_bottom - IDLE_BUTTON_HEIGHT
	_host._idle_workers_button.offset_left = column_left
	_host._idle_workers_button.offset_right = column_right
	_host._idle_workers_button.offset_top = idle_top - viewport_size_now.y
	_host._idle_workers_button.offset_bottom = stack_bottom - viewport_size_now.y
	_host._idle_workers_button.custom_minimum_size = Vector2(RESOURCE_COLUMN_WIDTH, IDLE_BUTTON_HEIGHT)
	var column_bottom: float = idle_top - IDLE_BUTTON_GAP
	var column_height: float = _host._resource_column.get_combined_minimum_size().y
	if column_height <= 0.0:
		column_height = maxf(_host._resource_column.offset_bottom - _host._resource_column.offset_top, 0.0)
	_host._resource_column.offset_left = column_left
	_host._resource_column.offset_right = column_right
	_host._resource_column.offset_top = column_bottom - column_height - viewport_size_now.y
	_host._resource_column.offset_bottom = column_bottom - viewport_size_now.y
	_host._resource_column.custom_minimum_size = Vector2(RESOURCE_COLUMN_WIDTH, column_height)


func apply_top_band_layout() -> void:
	if not _host.is_node_ready() or _host._top_right_bar == null:
		return
	var vp: Vector2 = viewport_size()
	var bar_min: Vector2 = _host._top_right_bar.get_combined_minimum_size()
	var bar_width: float = maxf(bar_min.x, TOP_RIGHT_BAR_WIDTH)
	var bar_height: float = maxf(bar_min.y, 36.0)
	_host._top_right_bar.offset_left = -(20.0 + bar_width)
	_host._top_right_bar.offset_right = -20.0
	var bar_left: float = vp.x - 20.0 - bar_width
	var bar_bottom: float = 16.0 + bar_height
	if _host._match_strip != null:
		var strip_min_width: float = _host._match_strip.get_combined_minimum_size().x
		var available_width: float = maxf((bar_left - 16.0 - vp.x * 0.5) * 2.0, 160.0)
		if _host._objective_kicker != null:
			_host._objective_kicker.visible = true
			if strip_min_width > available_width:
				_host._objective_kicker.visible = false
		var strip_width: float = strip_min_width
		if strip_width <= 0.0:
			strip_width = 410.0
		_host._match_strip.offset_left = -strip_width * 0.5
		_host._match_strip.offset_right = strip_width * 0.5
	if _host._chat_panel != null:
		var panel_width: float = minf(CHAT_PANEL_WIDTH, maxf(vp.x - 40.0, 240.0))
		var panel_top: float = bar_bottom + CHAT_PANEL_GAP
		var max_height: float = minf(CHAT_PANEL_MAX_HEIGHT, maxf(vp.y - panel_top - 20.0, 160.0))
		var line_count: int = maxi(_host._chat_panel.get_rendered_lines().size(), 1)
		var desired_height: float = CHAT_PANEL_BASE_HEIGHT + float(line_count) * CHAT_PANEL_LINE_HEIGHT
		var notice_label: Label = _host._chat_panel.get_notice_label()
		if notice_label != null and notice_label.is_visible_in_tree() and not notice_label.text.is_empty():
			desired_height += CHAT_PANEL_NOTICE_HEIGHT
		var panel_height: float = clampf(desired_height, CHAT_PANEL_MIN_HEIGHT, max_height)
		_host._chat_panel.set_band_rect(
			Rect2(vp.x - 20.0 - panel_width, panel_top, panel_width, panel_height)
		)
