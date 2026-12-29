class_name SkirmishHudDecor
extends Control
## Decorative overlay drawn above HUD cards: an inner brass/gold hairline and
## bright corner ticks give each 2 px dark-bronze framed wood/leather panel a
## crafted double-border look. Also draws the inner hairline overlays of every
## adopted [HudThemeFrameOverlay] (buttons, tiles, headers) in this same single
## CanvasItem so dozens of per-control overlay nodes cost no extra draw items.
##
## Presentation-only and non-interactive (`mouse_filter = IGNORE`). Redraws only
## when a tracked card/overlay rect, visibility or accent actually changes.

const FRAME_INSET: float = 3.0
const CORNER_LENGTH: float = 7.0
const FRAME_COLOR := Color(0.914, 0.784, 0.502, 0.52)
const TICK_COLOR := Color(0.969, 0.863, 0.608, 0.85)
const MIN_CARD_WIDTH: float = 60.0
const MIN_CARD_HEIGHT: float = 30.0

var _cards: Array[Control] = []
var _overlays: Array[HudThemeFrameOverlay] = []
var _hud: CanvasLayer = null
var _frames: Dictionary = {}
var _overlay_frames: Dictionary = {}
var _signals_connected: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)


func configure(cards: Array[Control], hud: CanvasLayer) -> void:
	_cards = cards
	_hud = hud
	_connect_visual_signals()
	_adopt_existing_overlays()
	queue_redraw()


## Finds the single HUD decor layer for [param item] under its CanvasLayer.
## Returns null for isolated controls/tests without a decor layer.
static func find_for_item(item: Control, _overlay: HudThemeFrameOverlay) -> SkirmishHudDecor:
	if item == null or not item.is_inside_tree():
		return null
	var node: Node = item.get_parent()
	while node != null and not (node is CanvasLayer):
		node = node.get_parent()
	if node == null:
		return null
	var found: Node = node.get_node_or_null(^"Root/HudDecor")
	if found is SkirmishHudDecor:
		return found as SkirmishHudDecor
	found = node.find_child("HudDecor", true, false)
	return found as SkirmishHudDecor


func _connect_visual_signals() -> void:
	if _signals_connected:
		# Still adopt overlays added to new hosts since the last configure.
		_adopt_existing_overlays()
		return
	_signals_connected = true
	for card: Control in _cards:
		_connect_host_signals(card)
	var root: Node = get_parent()
	if root != null:
		for child: Node in root.get_children():
			if child is Control:
				_connect_host_signals(child as Control)
	if _hud != null:
		if _hud.has_signal(&"hud_visibility_changed") and not _hud.is_connected(&"hud_visibility_changed", _on_visual_changed):
			_hud.connect(&"hud_visibility_changed", _on_visual_changed)
		var result_overlay: Control = _hud.get_node_or_null(^"Root/ResultOverlay") as Control
		if result_overlay != null:
			_connect_host_signals(result_overlay)


func _connect_host_signals(host: Control) -> void:
	if host == null or not is_instance_valid(host):
		return
	for signal_name: StringName in [&"resized", &"item_rect_changed", &"visibility_changed", &"tree_exiting"]:
		if host.has_signal(signal_name) and not host.is_connected(signal_name, _on_visual_changed):
			host.connect(signal_name, _on_visual_changed)


func _on_visual_changed() -> void:
	queue_redraw()


func _adopt_existing_overlays() -> void:
	var root: Node = get_parent()
	if root == null:
		return
	for node: Node in root.find_children("*", "Control", true, false):
		if node is HudThemeFrameOverlay:
			(node as HudThemeFrameOverlay)._try_adopt()


## Called by [HudThemeFrameOverlay] when it is attached under this decor layer.
func _adopt_overlay(overlay: HudThemeFrameOverlay, host: Control) -> void:
	if overlay == null or host == null or not is_instance_valid(overlay) or not is_instance_valid(host):
		return
	if not _can_adopt_host(host):
		# Fall back to self-drawing if the host is not under this decor layer.
		overlay._adopted = false
		overlay._decor = null
		overlay.visible = true
		return
	if not _overlays.has(overlay):
		_overlays.append(overlay)
		if not overlay.tree_exiting.is_connected(_on_overlay_exiting):
			overlay.tree_exiting.connect(_on_overlay_exiting.bind(overlay))
	_connect_host_signals(host)
	queue_redraw()


func _can_adopt_host(host: Control) -> bool:
	var root: Node = get_parent()
	if root == null or not root.is_ancestor_of(host):
		return false
	# The modal result panel draws above the decor layer; keep its own overlay
	# so its frame stays visible while card frames are suppressed.
	var node: Node = host
	while node != null and node != root:
		if node.name == &"ResultOverlay" or node.name == &"OnboardingHintPill":
			return false
		node = node.get_parent()
	return true


func _on_overlay_changed(overlay: HudThemeFrameOverlay) -> void:
	if overlay != null and is_instance_valid(overlay):
		queue_redraw()


func _on_overlay_exiting(overlay: HudThemeFrameOverlay) -> void:
	_overlays.erase(overlay)
	if not is_inside_tree():
		return
	queue_redraw()


func _is_suppressed() -> bool:
	if _hud == null or not is_instance_valid(_hud):
		return false
	if _hud.has_method("is_hud_visible") and not bool(_hud.call("is_hud_visible")):
		return true
	if _hud.has_method("is_result_visible") and bool(_hud.call("is_result_visible")):
		return true
	return false


func _draw() -> void:
	if _is_suppressed():
		return
	var xform: Transform2D = get_global_transform().affine_inverse()
	for card: Control in _cards:
		if card == null or not is_instance_valid(card) or not card.is_visible_in_tree():
			continue
		var rect: Rect2 = xform * card.get_global_rect()
		if rect.size.x < MIN_CARD_WIDTH or rect.size.y < MIN_CARD_HEIGHT:
			continue
		var radius: int = _card_inner_radius(card)
		var frame := Rect2(
			rect.position + Vector2(FRAME_INSET, FRAME_INSET),
			rect.size - Vector2(FRAME_INSET * 2.0, FRAME_INSET * 2.0)
		)
		draw_style_box(_frame_style(radius), frame)
		_draw_corner_ticks(frame)
	_draw_overlay_frames(xform)


func _draw_overlay_frames(xform: Transform2D) -> void:
	if _overlays.is_empty():
		return
	for index: int in range(_overlays.size() - 1, -1, -1):
		var overlay: HudThemeFrameOverlay = _overlays[index]
		if overlay == null or not is_instance_valid(overlay):
			_overlays.remove_at(index)
			continue
		var host: Control = overlay.get_parent() as Control
		if host == null or not is_instance_valid(host) or not host.is_visible_in_tree():
			continue
		var rect: Rect2 = xform * host.get_global_rect()
		var width: float = rect.size.x - overlay.inset * 2.0
		var height: float = rect.size.y - overlay.inset * 2.0
		if width <= 2.0 or height <= 2.0:
			continue
		var origin: Vector2 = rect.position + Vector2(overlay.inset, overlay.inset)
		if overlay.sheen > 0.0:
			var band := Rect2(
				origin.x + 2.0, origin.y + 1.0,
				maxf(width - 4.0, 0.0), minf(height * 0.32, 12.0)
			)
			draw_rect(band, Color(1.0, 0.93, 0.78, 0.055 * overlay.sheen), true)
		var frame := Rect2(origin, Vector2(width, height))
		draw_style_box(_overlay_style(overlay), frame)
		if overlay.corner_ticks:
			_draw_overlay_ticks(frame, overlay.accent, overlay.tick_length)


func _card_inner_radius(card: Control) -> int:
	var radius: int = 6
	var box: StyleBox = card.get_theme_stylebox("panel")
	if box is StyleBoxFlat:
		radius = maxi((box as StyleBoxFlat).corner_radius_top_left - 2, 3)
	return clampi(radius, 3, 9)


func _frame_style(radius: int) -> StyleBoxFlat:
	var key: String = str(radius)
	if _frames.has(key):
		return _frames[key] as StyleBoxFlat
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	style.draw_center = false
	style.border_color = FRAME_COLOR
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.anti_aliasing = true
	_frames[key] = style
	return style


func _overlay_style(overlay: HudThemeFrameOverlay) -> StyleBoxFlat:
	var key: String = "%d|%d|%s" % [overlay.radius, overlay.thickness, overlay.accent.to_html()]
	if _overlay_frames.has(key):
		return _overlay_frames[key] as StyleBoxFlat
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	style.draw_center = false
	style.border_color = overlay.accent
	style.set_border_width_all(overlay.thickness)
	style.set_corner_radius_all(maxi(overlay.radius, 0))
	style.anti_aliasing = true
	_overlay_frames[key] = style
	return style


func _draw_corner_ticks(frame: Rect2) -> void:
	var tl: Vector2 = frame.position
	var tr: Vector2 = Vector2(frame.end.x, frame.position.y)
	var bl: Vector2 = Vector2(frame.position.x, frame.end.y)
	var br: Vector2 = frame.end
	draw_line(tl + Vector2(0.0, CORNER_LENGTH), tl, TICK_COLOR, 1.0)
	draw_line(tl, tl + Vector2(CORNER_LENGTH, 0.0), TICK_COLOR, 1.0)
	draw_line(tr + Vector2(-CORNER_LENGTH, 0.0), tr, TICK_COLOR, 1.0)
	draw_line(tr, tr + Vector2(0.0, CORNER_LENGTH), TICK_COLOR, 1.0)
	draw_line(bl + Vector2(0.0, -CORNER_LENGTH), bl, TICK_COLOR, 1.0)
	draw_line(bl, bl + Vector2(CORNER_LENGTH, 0.0), TICK_COLOR, 1.0)
	draw_line(br + Vector2(-CORNER_LENGTH, 0.0), br, TICK_COLOR, 1.0)
	draw_line(br, br + Vector2(0.0, -CORNER_LENGTH), TICK_COLOR, 1.0)


func _draw_overlay_ticks(frame: Rect2, accent: Color, tick_length: float) -> void:
	var color := Color(accent.r, accent.g, accent.b, minf(accent.a + 0.25, 1.0))
	var pad: float = 2.0
	var length: float = minf(tick_length, minf(frame.size.x, frame.size.y) * 0.28)
	if length < 2.0:
		return
	var tl: Vector2 = frame.position + Vector2(pad, pad)
	var tr: Vector2 = Vector2(frame.end.x - pad, frame.position.y + pad)
	var bl: Vector2 = Vector2(frame.position.x + pad, frame.end.y - pad)
	var br: Vector2 = frame.end - Vector2(pad, pad)
	draw_line(tl + Vector2(0.0, length), tl, color, 1.5)
	draw_line(tl, tl + Vector2(length, 0.0), color, 1.5)
	draw_line(tr + Vector2(-length, 0.0), tr, color, 1.5)
	draw_line(tr, tr + Vector2(0.0, length), color, 1.5)
	draw_line(bl + Vector2(0.0, -length), bl, color, 1.5)
	draw_line(bl, bl + Vector2(length, 0.0), color, 1.5)
	draw_line(br + Vector2(-length, 0.0), br, color, 1.5)
	draw_line(br, br + Vector2(0.0, -length), color, 1.5)
