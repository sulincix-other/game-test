class_name MinimapObjectiveLayer
extends RefCounted
## Minimap capture-site marker collection + drawing for territory matches.
## Objectives are global information (always drawn above fog, beneath blips):
## each marker is a dark disc with a team-colored ring, an A/B/C letter, a
## capture-progress arc and a pulsing outer ring while contested.

const NEUTRAL_COLOR := Color(0.80, 0.84, 0.88, 0.95)
const OUTLINE_COLOR := Color(0.03, 0.04, 0.055, 0.95)
const BACKDROP_COLOR := Color(0.055, 0.07, 0.095, 0.94)
const LOCAL_RING_COLOR := Color(0.98, 0.95, 0.85, 0.95)
const LETTER_COLOR := Color(0.97, 0.96, 0.92, 1.0)
const CONTESTED_COLOR := Color(1.0, 0.54, 0.24, 1.0)
const CAPTURE_NEUTRAL_COLOR := Color(0.92, 0.86, 0.62, 1.0)
const CONTESTED_PULSE_SPEED: float = 5.2
const BASE_RADIUS: float = 9.0


## Team color for a capture-site marker ("neutral" when unowned).
static func owner_color(team_id: int) -> Color:
	if team_id <= 0:
		return NEUTRAL_COLOR
	return AccessibilityPalette.team_color(team_id)


## Local team id resolved through the world roster (falls back to player id).
static func resolve_local_team(world: Object, local_player_id: int) -> int:
	if world == null or not is_instance_valid(world):
		return local_player_id
	if world.has_method("get_player_team"):
		var raw: Variant = world.call("get_player_team", local_player_id)
		if raw is int or raw is float:
			return int(raw)
	return local_player_id


## Collects minimap marker dictionaries for placed capture sites. Returns []
## when territory is disabled or the world has no territory API.
static func collect_markers(
	world: Object, map_position: Callable, local_player_id: int
) -> Array[Dictionary]:
	var markers: Array[Dictionary] = []
	if world == null or not is_instance_valid(world):
		return markers
	if not _territory_active(world):
		return markers
	if not world.has_method("get_capture_sites"):
		return markers
	var raw_sites: Variant = world.call("get_capture_sites")
	if not (raw_sites is Array):
		return markers
	var local_team: int = resolve_local_team(world, local_player_id)
	var index: int = 0
	for raw_site: Variant in raw_sites as Array:
		if not (raw_site is Dictionary):
			continue
		var site: Dictionary = raw_site as Dictionary
		var raw_pos: Variant = site.get("position", Vector3.ZERO)
		var world_pos: Vector3 = raw_pos as Vector3 if raw_pos is Vector3 else Vector3.ZERO
		var pixel: Vector2 = map_position.call(world_pos) if map_position.is_valid() else Vector2.ZERO
		var owner_team: int = int(site.get("owner_team", 0))
		var capturing_team: int = int(site.get("capturing_team", 0))
		markers.append({
			"site_id": StringName(str(site.get("site_id", &""))),
			"letter": TerritoryHudModel.letter_for_index(index),
			"index": index,
			"position": pixel,
			"world_position": world_pos,
			"owner_team": owner_team,
			"capturing_team": capturing_team,
			"progress": clampf(float(site.get("progress", 0.0)), 0.0, 1.0),
			"contested": bool(site.get("contested", false)),
			"owner_color": owner_color(owner_team),
			"capture_color": (
				AccessibilityPalette.team_color(capturing_team) if capturing_team > 0
				else CAPTURE_NEUTRAL_COLOR
			),
			"is_local_owned": local_team > 0 and owner_team == local_team,
			"owner_shape": AccessibilityPalette.objective_shape(owner_team),
		})
		index += 1
	return markers


static func _territory_active(world: Object) -> bool:
	if world.has_method("is_territory_enabled"):
		return bool(world.call("is_territory_enabled"))
	if world.has_method("get_territory_options"):
		var raw: Variant = world.call("get_territory_options")
		if raw is Dictionary:
			return bool((raw as Dictionary).get("territory_enabled", false))
	return false


static func has_contested(markers: Array[Dictionary]) -> bool:
	for marker: Dictionary in markers:
		if bool(marker.get("contested", false)):
			return true
	return false


static func count_owned_by(markers: Array[Dictionary], team_id: int) -> int:
	if team_id <= 0:
		return 0
	var count: int = 0
	for marker: Dictionary in markers:
		if int(marker.get("owner_team", 0)) == team_id:
			count += 1
	return count


## Draws every marker on the minimap canvas.
static func draw(
	canvas: CanvasItem,
	markers: Array[Dictionary],
	pulse_time: float,
	font: Font
) -> void:
	if canvas == null:
		return
	for marker: Dictionary in markers:
		var pos: Vector2 = marker.get("position", Vector2.ZERO) as Vector2
		var owner_team: int = int(marker.get("owner_team", 0))
		var color: Color = marker.get("owner_color", NEUTRAL_COLOR) as Color
		var contested: bool = bool(marker.get("contested", false))
		var progress: float = clampf(float(marker.get("progress", 0.0)), 0.0, 1.0)
		var capturing_team: int = int(marker.get("capturing_team", 0))
		canvas.draw_circle(pos, BASE_RADIUS + 2.0, OUTLINE_COLOR)
		canvas.draw_circle(pos, BASE_RADIUS, BACKDROP_COLOR)
		var ring_width: float = 2.6 if owner_team > 0 else 1.5
		canvas.draw_arc(pos, BASE_RADIUS - 1.0, 0.0, TAU, 24, color, ring_width, true)
		if bool(marker.get("is_local_owned", false)):
			canvas.draw_arc(pos, BASE_RADIUS - 0.4, 0.0, TAU, 24, LOCAL_RING_COLOR, 1.0, true)
		var owner_shape: String = str(marker.get("owner_shape", ""))
		if not owner_shape.is_empty():
			var badge_center: Vector2 = pos + Vector2(BASE_RADIUS * 0.78, -BASE_RADIUS * 0.78)
			_draw_shape_badge(canvas, badge_center, 3.6, owner_shape, OUTLINE_COLOR)
			_draw_shape_badge(canvas, badge_center, 2.5, owner_shape, color if owner_team > 0 else LETTER_COLOR)
		if capturing_team > 0 and progress > 0.0:
			var start: float = -PI * 0.5
			canvas.draw_arc(
				pos, BASE_RADIUS + 2.6, start, start + TAU * progress, 24,
				marker.get("capture_color", CAPTURE_NEUTRAL_COLOR) as Color, 2.4, true
			)
		if contested:
			var pulse: float = 0.5 + 0.5 * sin(pulse_time * CONTESTED_PULSE_SPEED)
			var radius: float = BASE_RADIUS + 3.4 + pulse * 3.2
			var pulse_color := Color(
				CONTESTED_COLOR.r, CONTESTED_COLOR.g, CONTESTED_COLOR.b, 0.35 + 0.55 * (1.0 - pulse)
			)
			canvas.draw_arc(pos, radius, 0.0, TAU, 24, pulse_color, 2.0, true)
		if font != null:
			var letter: String = str(marker.get("letter", "?"))
			var text_size: Vector2 = font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10)
			var letter_color: Color = LETTER_COLOR if owner_team <= 0 else color.lightened(0.45)
			canvas.draw_string(
				font, pos + Vector2(-text_size.x * 0.5, text_size.y * 0.32),
				letter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, letter_color
			)

## Non-color owner team shape badge (circle/triangle/square/diamond) drawn at
## the top-right of an objective marker when a colorblind cue mode is active.
static func _draw_shape_badge(canvas: CanvasItem, center: Vector2, radius: float, shape: String, color: Color) -> void:
	match shape:
		"triangle":
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0.0, -radius),
				center + Vector2(radius * 0.95, radius * 0.78),
				center + Vector2(-radius * 0.95, radius * 0.78),
			]), color)
		"square":
			canvas.draw_rect(Rect2(center - Vector2(radius * 0.82, radius * 0.82), Vector2(radius * 1.64, radius * 1.64)), color)
		"diamond":
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0.0, -radius), center + Vector2(radius, 0.0),
				center + Vector2(0.0, radius), center + Vector2(-radius, 0.0),
			]), color)
		_:
			canvas.draw_circle(center, radius * 0.85, color)
