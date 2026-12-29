class_name HudThemeFrameOverlay
extends Control
## Draws the inner brass/gold hairline of the double-layer HUD frame over a
## 2 px dark-bronze outer border, with optional corner ticks and top sheen.
## Non-interactive presentation-only overlay; attach with [method attach].
##
## When attached under a HUD's [SkirmishHudDecor] layer the frame is drawn by
## that single full-screen decor CanvasItem instead of by this node, keeping
## this node (same name/API) for accent updates while collapsing dozens of
## per-button/per-tile draw items into one. Standalone overlays (result modal,
## hidden hint, onboarding pill, isolated tests) keep drawing themselves.

var radius: int = 6
var inset: float = 2.5
var accent: Color = Color(0.914, 0.784, 0.502, 0.55)
var thickness: int = 1
var corner_ticks: bool = false
var tick_length: float = 6.0
var sheen: float = 0.0

var _style: StyleBoxFlat = null
var _style_key: String = ""
var _decor: SkirmishHudDecor = null
var _adopted: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	_try_adopt()


## Creates and attaches an overlay as the first child of [param host] so it
## draws above the host stylebox but beneath its content children.
static func attach(host: Control, accent_color: Color, corner_radius: int = 6, tick_ticks: bool = false) -> HudThemeFrameOverlay:
	if host == null:
		return null
	var existing: HudThemeFrameOverlay = host.get_node_or_null(^"HudInnerFrame") as HudThemeFrameOverlay
	if existing == null:
		existing = HudThemeFrameOverlay.new()
		existing.name = "HudInnerFrame"
		host.add_child(existing)
		host.move_child(existing, 0)
		existing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if not host.resized.is_connected(existing.queue_redraw):
			host.resized.connect(existing.queue_redraw)
	else:
		existing._try_adopt()
	existing.configure(accent_color, corner_radius, tick_ticks)
	return existing


func configure(accent_color: Color, corner_radius: int = 6, tick_ticks: bool = false) -> void:
	accent = accent_color
	radius = corner_radius
	corner_ticks = tick_ticks
	_notify_changed()


func set_accent(accent_color: Color) -> void:
	if accent == accent_color:
		return
	accent = accent_color
	_notify_changed()


func is_adopted_by_decor() -> bool:
	return _adopted


## Attempts adoption by the owning HUD decor layer. Safe to call repeatedly;
## non-HUD overlays (modal result panel, hidden hint, onboarding pill) stay
## self-drawing so their visibility/suppression rules remain unchanged.
func _try_adopt() -> void:
	if _adopted or not is_inside_tree():
		return
	var host: Control = get_parent() as Control
	if host == null or host.name == &"OnboardingHintPill":
		return
	var decor: SkirmishHudDecor = SkirmishHudDecor.find_for_item(host, self)
	if decor == null:
		return
	_decor = decor
	_adopted = true
	visible = false
	decor._adopt_overlay(self, host)


func _notify_changed() -> void:
	if _adopted and _decor != null and is_instance_valid(_decor):
		_decor._on_overlay_changed(self)
	else:
		queue_redraw()


func _draw() -> void:
	if _adopted:
		return
	var width: float = size.x - inset * 2.0
	var height: float = size.y - inset * 2.0
	if width <= 2.0 or height <= 2.0:
		return
	if sheen > 0.0:
		var band := Rect2(inset + 2.0, inset + 1.0, maxf(width - 4.0, 0.0), minf(height * 0.32, 12.0))
		draw_rect(band, Color(1.0, 0.93, 0.78, 0.055 * sheen), true)
	draw_style_box(_frame_style(), Rect2(inset, inset, width, height))
	if corner_ticks:
		_draw_corner_ticks(Rect2(inset, inset, width, height))


func _frame_style() -> StyleBoxFlat:
	var key: String = "%.2f|%d|%d|%s" % [inset, radius, thickness, accent.to_html()]
	if _style != null and key == _style_key:
		return _style
	_style_key = key
	if _style == null:
		_style = StyleBoxFlat.new()
		_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		_style.draw_center = false
		_style.border_color = accent
		_style.set_border_width_all(thickness)
		_style.set_corner_radius_all(maxi(radius, 0))
		_style.anti_aliasing = true
	return _style


func _draw_corner_ticks(frame: Rect2) -> void:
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
