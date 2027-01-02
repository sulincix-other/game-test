class_name MinimapPingLayer
extends RefCounted
## Fading under-attack ping ring state + drawing helpers split out of
## [SkirmishMinimap] to keep that control inside the line budget. Pure
## presentation: pings fade over time, merge nearby markers and never mutate
## gameplay state.

const PING_DEFAULT_DURATION: float = 2.5
const PING_MERGE_RADIUS_PX: float = 9.0
const MAX_PINGS: int = 8
const COLOR_PING_BUILDING := Color("#ff3b2f")
const COLOR_PING_UNIT := Color("#ff8a3c")
const COLOR_PING_RELIC := Color("#ffd54a")
const PING_RELIC_DURATION: float = 3.5


## Adds or refreshes one ping in [param pings] (merged when within the merge
## radius of an existing marker). Returns true when a new marker was created.
static func add_ping(
	pings: Array[Dictionary], world_position: Vector3, minimap_pos: Vector2,
	color: Color, duration: float, severity: StringName
) -> bool:
	for index: int in range(pings.size()):
		var existing: Dictionary = pings[index]
		var existing_pos: Vector2 = existing.get("minimap_pos", Vector2.ZERO) as Vector2
		if existing_pos.distance_to(minimap_pos) <= PING_MERGE_RADIUS_PX:
			existing["world_position"] = world_position
			existing["minimap_pos"] = minimap_pos
			existing["remaining"] = duration
			existing["duration"] = duration
			existing["color"] = color
			existing["severity"] = severity
			pings[index] = existing
			return false
	if pings.size() >= MAX_PINGS:
		pings.pop_front()
	pings.append({
		"world_position": world_position, "minimap_pos": minimap_pos,
		"remaining": duration, "duration": duration,
		"color": color, "severity": severity,
	})
	return true


## Fades pings by [param delta]; removes expired markers. Returns true when any
## ping state changed (caller queues a redraw).
static func advance(pings: Array[Dictionary], delta: float) -> bool:
	if pings.is_empty():
		return false
	var step: float = maxf(delta, 0.0)
	if step <= 0.0:
		return false
	for index: int in range(pings.size() - 1, -1, -1):
		var ping: Dictionary = pings[index]
		var remaining: float = float(ping.get("remaining", 0.0)) - step
		if remaining <= 0.0:
			pings.remove_at(index)
		else:
			ping["remaining"] = remaining
			pings[index] = ping
	return true


## Draws expanding/fading rings for each active ping on [param canvas].
static func draw_pings(canvas: CanvasItem, pings: Array[Dictionary]) -> void:
	for ping: Dictionary in pings:
		var duration: float = maxf(float(ping.get("duration", PING_DEFAULT_DURATION)), 0.0001)
		var remaining: float = clampf(float(ping.get("remaining", 0.0)), 0.0, duration)
		var progress: float = 1.0 - remaining / duration
		var alpha: float = clampf(remaining / duration, 0.0, 1.0)
		var center: Vector2 = ping.get("minimap_pos", Vector2.ZERO) as Vector2
		var color: Color = ping.get("color", COLOR_PING_UNIT) as Color
		var radius: float = lerpf(4.0, 17.0, progress)
		canvas.draw_arc(center, radius, 0.0, TAU, 26, Color(0.02, 0.03, 0.04, alpha * 0.85), 4.0)
		canvas.draw_arc(center, radius, 0.0, TAU, 26, Color(color.r, color.g, color.b, alpha), 2.4)
		canvas.draw_arc(center, radius * 0.55, 0.0, TAU, 20, Color(color.r, color.g, color.b, alpha * 0.9), 1.8)
		canvas.draw_circle(center, 3.0, Color(0.02, 0.03, 0.04, alpha * 0.8))
		canvas.draw_circle(center, 2.2, Color(color.r, color.g, color.b, alpha))
