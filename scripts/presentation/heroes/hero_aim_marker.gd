class_name HeroAimMarker
extends Control
## Small world-projected landing marker for the hero ranged reticle.
## Draws a ring + ticks at the projected exact aim point; colours encode state
## (neutral = gold, target = red-orange, clamped = dim blue-grey lock).

const STATE_NEUTRAL: StringName = &"neutral"
const STATE_TARGET: StringName = &"target"
const STATE_CLAMPED: StringName = &"clamped"
const COLOR_NEUTRAL: Color = Color(1.0, 0.82, 0.38, 0.95)
const COLOR_TARGET: Color = Color(1.0, 0.42, 0.28, 1.0)
const COLOR_CLAMPED: Color = Color(0.60, 0.68, 0.78, 0.72)
const SHADOW_COLOR: Color = Color(0.0, 0.0, 0.0, 0.55)
const MARKER_SIZE: float = 44.0

var _state: StringName = STATE_NEUTRAL


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(MARKER_SIZE, MARKER_SIZE)
	size = Vector2(MARKER_SIZE, MARKER_SIZE)
	visible = false


func set_state(state: StringName) -> void:
	var normalized: StringName = state
	if normalized != STATE_TARGET and normalized != STATE_CLAMPED:
		normalized = STATE_NEUTRAL
	if _state == normalized:
		return
	_state = normalized
	queue_redraw()


func get_state() -> StringName:
	return _state


## Compact aim readout: range/trajectory for neutral, target name for locks,
## "Max range N m" when the crosshair is clamped beyond weapon range.
static func format_readout(info: Dictionary) -> String:
	if not bool(info.get("valid", false)):
		return ""
	var max_range: int = roundi(maxf(float(info.get("max_range", 0.0)), 0.0))
	var angle: float = float(info.get("launch_angle_degrees", 0.0))
	if bool(info.get("clamped", false)):
		return "Max range %d m  ·  arc %.1f°" % [max_range, angle]
	var distance: float = float(info.get("aim_distance", 0.0))
	if StringName(info.get("state", &"neutral")) == STATE_TARGET:
		var target_name: String = String(info.get("target_name", ""))
		if target_name.is_empty():
			target_name = "Target"
		return "%s  ·  %.1f / %d m  ·  arc %.1f°" % [target_name, distance, max_range, angle]
	return "%.1f / %d m  ·  arc %.1f°" % [distance, max_range, angle]


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var color: Color = COLOR_NEUTRAL
	if _state == STATE_TARGET:
		color = COLOR_TARGET
	elif _state == STATE_CLAMPED:
		color = COLOR_CLAMPED
	var radius: float = 10.5 if _state == STATE_TARGET else (9.0 if _state == STATE_CLAMPED else 8.0)
	draw_arc(center, radius, 0.0, TAU, 24, SHADOW_COLOR, 3.6, true)
	draw_arc(center, radius, 0.0, TAU, 24, color, 2.2, true)
	draw_circle(center, 2.6, SHADOW_COLOR)
	draw_circle(center, 1.5, color)
	for diagonal: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var dir: Vector2 = diagonal.normalized()
		draw_line(center + dir * (radius + 2.5), center + dir * (radius + 6.5), SHADOW_COLOR, 3.2, true)
		if _state != STATE_CLAMPED:
			draw_line(center + dir * (radius + 2.5), center + dir * (radius + 6.5), color, 2.0, true)
	if _state == STATE_CLAMPED:
		# Short horizontal bars communicate a locked/clamped landing point.
		draw_line(center + Vector2(-4.0, 0.0), center + Vector2(4.0, 0.0), color, 1.8, true)
