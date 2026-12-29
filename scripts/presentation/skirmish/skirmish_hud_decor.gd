class_name SkirmishHudDecor
extends Control
## Decorative overlay drawn above HUD cards: an inner brass/gold hairline and
## bright corner ticks give each 2 px dark-bronze framed wood/leather panel a
## crafted double-border look.
##
## Presentation-only and non-interactive (`mouse_filter = IGNORE`). Redraws only
## when a tracked card's rect or visibility changes.

const FRAME_INSET: float = 3.0
const CORNER_LENGTH: float = 7.0
const FRAME_COLOR := Color(0.914, 0.784, 0.502, 0.52)
const TICK_COLOR := Color(0.969, 0.863, 0.608, 0.85)
const MIN_CARD_WIDTH: float = 60.0
const MIN_CARD_HEIGHT: float = 30.0

var _cards: Array[Control] = []
var _hud: CanvasLayer = null
var _frames: Dictionary = {}
var _last_signature: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)


func configure(cards: Array[Control], hud: CanvasLayer) -> void:
	_cards = cards
	_hud = hud
	_last_signature = ""
	queue_redraw()


func _process(_delta: float) -> void:
	var signature: String = _compute_signature()
	if signature == _last_signature:
		return
	_last_signature = signature
	queue_redraw()


func _compute_signature() -> String:
	if _is_suppressed():
		return "suppressed"
	var parts: PackedStringArray = PackedStringArray()
	for card: Control in _cards:
		if card == null or not is_instance_valid(card) or not card.is_visible_in_tree():
			continue
		var rect: Rect2 = card.get_global_rect()
		parts.append("%s:%d:%d:%d:%d" % [
			card.name, int(rect.position.x), int(rect.position.y), int(rect.size.x), int(rect.size.y),
		])
	return "|".join(parts)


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
