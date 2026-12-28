extends Control
## Standalone visual review harness for [ChatPanel] (presentation only).
##
## Draws a mock minimap and HUD command band so screenshots and manual checks
## prove the open panel fills the band to the right of the minimap without
## rising above the minimap's top edge. No gameplay rules live here.

const MINIMAP_SIZE: Vector2 = Vector2(216.0, 216.0)
const BOTTOM_MARGIN: float = 20.0
const LEFT_MARGIN: float = 20.0
const BAND_GAP: float = 44.0
const CHAT_BAND_WIDTH: float = 470.0
const MOCK_ITEMS: Array[String] = ["BUILD", "TRAIN", "WORKER", "LOG"]

var _chat_panel: ChatPanel = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	_on_resized()


func get_chat_panel() -> ChatPanel:
	return _chat_panel


## Minimap rect in local coordinates, anchored bottom-left like the real HUD.
func get_minimap_rect() -> Rect2:
	var area: Rect2 = _area()
	return Rect2(
		area.position.x + LEFT_MARGIN,
		area.end.y - BOTTOM_MARGIN - MINIMAP_SIZE.y,
		MINIMAP_SIZE.x,
		MINIMAP_SIZE.y
	)


## Band slice right of the minimap that the host hands to [method ChatPanel.set_band_rect].
func get_band_rect() -> Rect2:
	var minimap: Rect2 = get_minimap_rect()
	return Rect2(minimap.end.x + BAND_GAP, minimap.position.y, CHAT_BAND_WIDTH, minimap.size.y)


func _area() -> Rect2:
	if size.x >= 1.0 and size.y >= 1.0:
		return Rect2(Vector2.ZERO, size)
	return get_viewport_rect()


func _build() -> void:
	if _chat_panel != null:
		return
	_chat_panel = ChatPanel.new()
	_chat_panel.name = "ChatPanel"
	add_child(_chat_panel)
	_chat_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _on_resized() -> void:
	if _chat_panel == null:
		return
	_chat_panel.set_band_rect(get_band_rect())
	queue_redraw()


func _draw() -> void:
	var area: Rect2 = _area()
	# Mock battlefield backdrop (broad low-poly color blocks).
	draw_rect(area, Color(0.118, 0.153, 0.125, 1.0))
	draw_rect(Rect2(0.0, 0.0, area.size.x, area.size.y * 0.45), Color(0.137, 0.176, 0.149, 1.0))
	draw_circle(Vector2(area.size.x * 0.32, area.size.y * 0.38), 170.0, Color(0.157, 0.196, 0.161, 1.0))
	draw_circle(Vector2(area.size.x * 0.74, area.size.y * 0.26), 120.0, Color(0.145, 0.180, 0.150, 1.0))
	var font: Font = get_theme_default_font()
	# Mock minimap.
	var minimap: Rect2 = get_minimap_rect()
	var minimap_style := StyleBoxFlat.new()
	minimap_style.bg_color = Color(0.055, 0.075, 0.098, 0.96)
	minimap_style.border_color = Color(0.792, 0.635, 0.353, 0.62)
	minimap_style.set_border_width_all(1)
	minimap_style.set_corner_radius_all(6)
	draw_style_box(minimap_style, minimap)
	draw_rect(minimap.grow(-10.0), Color(0.114, 0.153, 0.125, 1.0))
	draw_circle(minimap.position + Vector2(56.0, 62.0), 14.0, Color(0.29, 0.565, 0.90, 0.9))
	draw_circle(minimap.position + Vector2(158.0, 150.0), 14.0, Color(0.90, 0.38, 0.34, 0.9))
	draw_string(font, minimap.position + Vector2(12.0, 24.0), "MINIMAP", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(0.86, 0.76, 0.55, 0.85))
	draw_string(font, minimap.position + Vector2(12.0, minimap.size.y - 10.0), "top y = %.0f" % minimap.position.y, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(0.68, 0.72, 0.78, 0.75))
	# Mock command band right of the minimap.
	var band_left: float = minimap.end.x + 16.0
	var band_area := Rect2(band_left, minimap.position.y, area.end.x - BOTTOM_MARGIN - band_left, minimap.size.y)
	draw_rect(band_area, Color(0.047, 0.063, 0.086, 0.55))
	draw_rect(band_area, Color(0.792, 0.635, 0.353, 0.28), false, 1.0)
	draw_string(font, band_area.position + Vector2(10.0, 18.0), "HUD COMMAND BAND", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color(0.62, 0.68, 0.75, 0.75))
	var tile_x: float = get_band_rect().end.x + 16.0
	for index: int in range(MOCK_ITEMS.size()):
		var tile := Rect2(tile_x + float(index) * 86.0, minimap.position.y + 34.0, 78.0, 78.0)
		if tile.end.x > area.end.x - BOTTOM_MARGIN:
			break
		draw_rect(tile, Color(0.086, 0.106, 0.137, 0.85))
		draw_rect(tile, Color(0.792, 0.635, 0.353, 0.35), false, 1.0)
		draw_string(font, tile.position + Vector2(6.0, 46.0), MOCK_ITEMS[index], HORIZONTAL_ALIGNMENT_CENTER, tile.size.x - 12.0, 10, Color(0.68, 0.72, 0.78, 0.85))
	# Harness caption.
	draw_string(font, Vector2(24.0, 34.0), "WARS OF ZURNA — ChatPanel review harness (presentation only)", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color(0.945, 0.925, 0.875, 0.92))
	draw_string(font, Vector2(24.0, 56.0), "Enter: open chat · Tab: ALL/TEAM · Esc: close · /t and /all prefixes · no ScrollContainer · max 7 lines · band rect never crosses minimap top", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color(0.68, 0.72, 0.78, 0.85))
