class_name HeroCrosshairControl
extends Control
## Third-person hero reticle: dark halo keeps it readable on bright terrain;
## ring + corner brackets light up when a hostile is in reach (shape + colour,
## not colour alone), diagonal amber ticks mark ranged aim, and a fading outer
## pulse confirms strikes (gold = hit, grey = miss).

const IDLE_COLOR := Color(0.97, 0.95, 0.88, 0.96)
const TARGET_COLOR := Color(1.0, 0.46, 0.32, 1.0)
const AIM_COLOR := Color(1.0, 0.80, 0.32, 1.0)
const HIT_COLOR := Color(1.0, 0.88, 0.48, 1.0)
const MISS_COLOR := Color(0.76, 0.78, 0.82, 0.78)
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.62)
const AIM_RADIUS := 8.0

var _target_in_reach: bool = false
var _ranged_aim: bool = false
var _flash: float = 0.0
var _flash_hit: bool = false


func set_target_in_reach(value: bool) -> void:
	if _target_in_reach == value:
		return
	_target_in_reach = value
	queue_redraw()


func is_target_in_reach() -> bool:
	return _target_in_reach


func set_ranged_aim(value: bool) -> void:
	if _ranged_aim == value:
		return
	_ranged_aim = value
	queue_redraw()


func is_ranged_aim() -> bool:
	return _ranged_aim


func set_flash(amount: float, hit: bool) -> void:
	var clamped: float = clampf(amount, 0.0, 1.0)
	if is_equal_approx(clamped, _flash) and (clamped <= 0.0 or hit == _flash_hit):
		return
	_flash = clamped
	_flash_hit = hit
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var base_color: Color = IDLE_COLOR
	if _ranged_aim:
		base_color = AIM_COLOR
	elif _target_in_reach:
		base_color = TARGET_COLOR
	var radius: float = AIM_RADIUS if _ranged_aim else (10.5 if _target_in_reach else 9.0)
	var highlighted: bool = _ranged_aim or _target_in_reach
	if highlighted:
		draw_arc(center, radius, 0.0, TAU, 36, Color(base_color.r, base_color.g, base_color.b, 0.20), 7.0, true)
	draw_arc(center, radius, 0.0, TAU, 36, SHADOW_COLOR, 4.4, true)
	draw_arc(center, radius, 0.0, TAU, 36, base_color, 2.4 if highlighted else 1.8, true)
	draw_circle(center, 3.3, SHADOW_COLOR)
	draw_circle(center, 1.8, base_color)
	var tick_inner: float = radius + 2.6
	var tick_outer: float = radius + 7.6
	for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(center + direction * tick_inner, center + direction * tick_outer, SHADOW_COLOR, 3.8, true)
		draw_line(center + direction * tick_inner, center + direction * tick_outer, base_color, 2.0, true)
	if _ranged_aim:
		# Tighter amber reticle with diagonal range ticks: distinct from melee lock.
		for diagonal: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var aim_dir: Vector2 = diagonal.normalized()
			draw_line(center + aim_dir * (radius + 5.0), center + aim_dir * (radius + 10.0), SHADOW_COLOR, 3.8, true)
			draw_line(center + aim_dir * (radius + 5.0), center + aim_dir * (radius + 10.0), AIM_COLOR, 2.4, true)
	elif _target_in_reach:
		# Corner brackets + lock arcs keep "in reach" readable without colour alone.
		for diagonal: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var dir_n: Vector2 = diagonal.normalized()
			draw_line(center + dir_n * (radius + 2.0), center + dir_n * (radius + 7.0), SHADOW_COLOR, 3.8, true)
			draw_line(center + dir_n * (radius + 2.0), center + dir_n * (radius + 7.0), TARGET_COLOR, 2.2, true)
			var corner_angle: float = diagonal.angle()
			draw_arc(center, radius + 4.6, corner_angle - 0.32, corner_angle + 0.32, 7, SHADOW_COLOR, 3.4, true)
			draw_arc(center, radius + 4.6, corner_angle - 0.32, corner_angle + 0.32, 7, TARGET_COLOR, 1.8, true)
	if _flash > 0.0:
		var flash_color: Color = HIT_COLOR if _flash_hit else MISS_COLOR
		flash_color.a *= _flash
		draw_arc(center, radius + 6.0 + (1.0 - _flash) * 13.0, 0.0, TAU, 36, flash_color, 2.8, true)
		if _flash_hit:
			for diagonal: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				var hit_dir: Vector2 = diagonal.normalized()
				draw_line(center + hit_dir * 6.0, center + hit_dir * 10.0, flash_color, 2.4, true)
