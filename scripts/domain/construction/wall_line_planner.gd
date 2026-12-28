class_name WallLinePlanner
extends RefCounted
## Pure geometry for chained (Age-of-Empires-style) wall placement. Turns a
## ground drag from [param start] to [param end] into evenly spaced wall centers
## one footprint width apart, capped to a protocol-safe segment maximum.
##
## The first segment always anchors at the drag start and the line extends
## toward the cursor. The world still validates every center individually and
## the server owns all spending/spawning; this helper is only shared math.

const DEFAULT_SPACING: float = 2.0
const MIN_SPACING: float = 0.5
## Hard cap on wall segments produced by one drag (matches the world batch cap).
const MAX_SEGMENTS: int = 24
## Alias used by SkirmishWorld batching and integration tests.
const MAX_WALL_LINE_SEGMENTS: int = MAX_SEGMENTS


## True when [param definition] is a wall (blocks movement) and may be chained.
static func is_wall(definition: Variant) -> bool:
	return SiegeRules.is_wall_definition(definition)


## Step distance between consecutive wall centers: the shorter footprint axis
## (2.0 m for every authored wall), falling back to [constant DEFAULT_SPACING].
static func get_segment_spacing(definition: Variant) -> float:
	var footprint: Vector2 = _read_footprint(definition)
	if footprint == Vector2.ZERO:
		return DEFAULT_SPACING
	return maxf(minf(absf(footprint.x), absf(footprint.y)), MIN_SPACING)


## Number of segments a drag covers: 1 for a click, floor(distance / spacing)+1
## for a drag, clamped to [1, max_segments].
static func get_segment_count(
	start: Vector3, end: Vector3, spacing: float, max_segments: int = MAX_SEGMENTS
) -> int:
	var step: float = _sanitize_spacing(spacing)
	var limit: int = maxi(max_segments, 1)
	var distance: float = Vector2(end.x - start.x, end.z - start.z).length()
	if not is_finite(distance):
		return 1
	var count: int = int(floor(distance / step + 0.0001)) + 1
	return clampi(count, 1, limit)


## Wall centers for the drag from [param start] to [param end] (XZ line, y
## copied from the start point; callers re-anchor to the terrain).
static func plan_centers(
	start: Vector3, end: Vector3, spacing: float, max_segments: int = MAX_SEGMENTS
) -> Array[Vector3]:
	var step: float = _sanitize_spacing(spacing)
	var count: int = get_segment_count(start, end, step, max_segments)
	var centers: Array[Vector3] = []
	var flat_start := Vector2(start.x, start.z)
	var delta := Vector2(end.x - start.x, end.z - start.z)
	var direction: Vector2 = delta.normalized() if delta.length() > 0.0001 else Vector2.ZERO
	for index: int in range(count):
		var point: Vector2 = flat_start + direction * (step * float(index))
		centers.append(Vector3(point.x, start.y, point.y))
	return centers


## Folds an arbitrary yaw into the symmetric range of a square wall footprint:
## [0, PI/2] radians (0..90 degrees). Wall segments are 2x2 m squares, so yaw
## and yaw + 90 degrees are the same physical wall.
static func normalize_wall_yaw(yaw: float) -> float:
	if not is_finite(yaw):
		return 0.0
	return fposmod(yaw, PI * 0.5)


## Yaw (rotation.y) that aligns a wall segment's local X edge with the XZ
## direction [param direction]. Returned folded into [0, 90] degrees for the
## square wall footprint.
static func get_yaw_for_direction(direction: Vector2) -> float:
	if direction.length_squared() <= 0.000001:
		return 0.0
	return normalize_wall_yaw(atan2(-direction.y, direction.x))


## Yaw for the drag from [param start] to [param end].
static func get_line_yaw(start: Vector3, end: Vector3) -> float:
	return get_yaw_for_direction(Vector2(end.x - start.x, end.z - start.z))


## Planned wall segments for one drag: each entry is {"center": Vector3,
## "yaw": float}. Every segment is oriented along the drag direction, so its
## 2 m edge faces the drag and the projected spacing along 0-90 degree drags
## stays [method get_segment_spacing] (no diagonal gaps or overlaps).
static func plan_segments(
	start: Vector3, end: Vector3, spacing: float, max_segments: int = MAX_SEGMENTS
) -> Array[Dictionary]:
	var centers: Array[Vector3] = plan_centers(start, end, spacing, max_segments)
	var yaw: float = get_line_yaw(start, end)
	var result: Array[Dictionary] = []
	for center: Vector3 in centers:
		result.append({"center": center, "yaw": yaw})
	return result


static func _sanitize_spacing(spacing: float) -> float:
	if not is_finite(spacing) or spacing < MIN_SPACING:
		return DEFAULT_SPACING
	return spacing


static func _read_footprint(definition: Variant) -> Vector2:
	if definition == null:
		return Vector2.ZERO
	var raw: Variant = null
	if definition is Object:
		raw = (definition as Object).get("footprint")
	elif definition is Dictionary:
		raw = (definition as Dictionary).get("footprint")
	if raw is Vector2:
		return raw as Vector2
	return Vector2.ZERO
