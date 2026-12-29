class_name WallLinePlanner
extends RefCounted
## Pure geometry for chained wall/gate/bridge placement. Free-angle chains use
## [method plan_free_segments]: a drag from [param start] to [param end] becomes
## evenly spaced rotated segments whose full rotation.y aligns local +X with the
## drag direction, so adjacent segments touch/overlap without gaps at any angle
## (walls pass spacing <= 1.1 m; bridges pass their 2.2 m local +X length). The
## legacy tile helpers below remain compatible for tile paths.
##
## The server still validates every segment individually; this helper is shared
## planning math only.

const DEFAULT_SPACING: float = 1.1
const MIN_SPACING: float = 0.5
## Maximum center-to-center spacing for a gap-free free-angle wall line:
## stone-tier walls/gates are 2.2 m wide (watchtower width), wooden palisades
## stay 1.1 m; bridges/ditches may also chain at 2.2 m.
const MAX_FREE_SPACING: float = 2.2
## Wall/gate snap radius as a fraction of the candidate segment spacing
## (0.8 * 2.2 = 1.76 m for stone, 0.88 m for wooden palisades).
const WALL_SNAP_RADIUS_FACTOR: float = 0.8
## Max center offset / lateral drift tolerated when recognizing collinear
## flush wall neighbors for gate pairing and outer-end support checks.
const WALL_JOIN_POSITION_TOLERANCE: float = 0.15
## Minimum center distance (fraction of the flush distance) for an overlapping
## collinear segment to count as the adjacent neighbor (rejects stacked walls).
const WALL_JOIN_MIN_ALONG_FACTOR: float = 0.4
## Min |dot| between local +X axes for two walls to count as collinear.
const WALL_JOIN_AXIS_ALIGN_DOT: float = 0.996
## OBB overlap growth used to detect any touching wall (corner/T/angled).
const WALL_PAIR_TOUCH_SLOP: float = 0.08
## Maximum spacing honored for bridge chains (long local +X footprint axis).
const MAX_CHAIN_SPACING: float = 2.2
## Hard cap on wall segments produced by one drag (matches the world and
## network codec batch cap).
const MAX_SEGMENTS: int = 64
## Alias used by SkirmishWorld batching and integration tests.
const MAX_WALL_LINE_SEGMENTS: int = MAX_SEGMENTS


## Explicit defensive tower ids (all share the 2.2 m square footprint of
## stone-tier walls/gates so they can snap flush to walls and each other).
const DEFENSIVE_TOWER_IDS: Array[StringName] = [
	&"building.watchtower",
	&"building.guard_tower",
	&"building.ballista_tower",
	&"building.grand_bastion",
]


## True when [param definition] is a wall/gate (blocks movement, not bridge or
## ditch natural earthwork).
static func is_wall(definition: Variant) -> bool:
	if definition == null or _read_bridge(definition) or _read_ditch(definition):
		return false
	return SiegeRules.is_wall_definition(definition)


## True for the defensive tower family (Watchtower, Guard Tower, Ballista
## Tower, Grand Bastion), recognized by explicit stable id or the `tower` tag.
## Bridges, ditches and walls/gates are never towers.
static func is_defensive_tower(definition: Variant) -> bool:
	if definition == null or is_wall(definition):
		return false
	if _read_bridge(definition) or _read_ditch(definition):
		return false
	var raw_id: Variant = null
	var raw_tags: Variant = null
	if definition is Object:
		var obj: Object = definition as Object
		raw_id = obj.get("building_id")
		if raw_id == null:
			raw_id = obj.get("id")
		raw_tags = obj.get("tags")
	elif definition is Dictionary:
		var data: Dictionary = definition as Dictionary
		raw_id = data.get("building_id", data.get("id", null))
		raw_tags = data.get("tags", null)
	if raw_id is StringName or raw_id is String:
		if DEFENSIVE_TOWER_IDS.has(StringName(String(raw_id))):
			return true
	if raw_tags is Array:
		for raw_tag: Variant in raw_tags as Array:
			if raw_tag is StringName or raw_tag is String:
				if StringName(String(raw_tag)) == &"tower":
					return true
	return false


## True for definitions that participate in fortification auto-snap: walls,
## gates and defensive towers. Bridges, ditches and ordinary buildings keep
## free placement without snapping.
static func is_snap_anchor(definition: Variant) -> bool:
	return is_wall(definition) or is_defensive_tower(definition)


## True when [param definition] may be placed as a chained line: walls, gates,
## wooden bridges and ditches.
static func is_chainable(definition: Variant) -> bool:
	if definition == null:
		return false
	return is_wall(definition) or _read_bridge(definition) or _read_ditch(definition)


## Reference spacing between consecutive chain centers along the chain axis:
## long footprint axis for bridges/ditches, shorter footprint axis for
## walls/gates (stone-tier walls/gates 2.2 m, wooden palisade 1.1 m), falling
## back to [constant DEFAULT_SPACING].
static func get_segment_spacing(definition: Variant) -> float:
	if _read_bridge(definition) or _read_ditch(definition):
		var long_footprint: Vector2 = _read_footprint(definition)
		if long_footprint == Vector2.ZERO:
			return MAX_CHAIN_SPACING
		return maxf(
			maxf(absf(long_footprint.x), absf(long_footprint.y)), MIN_SPACING
		)
	var footprint: Vector2 = _read_footprint(definition)
	if footprint == Vector2.ZERO:
		return DEFAULT_SPACING
	return maxf(minf(absf(footprint.x), absf(footprint.y)), MIN_SPACING)


## Tile cell containing [param position] on the 1.1 m lattice.
static func get_tile_at(position: Vector3) -> Vector2i:
	return BuildGrid.get_tile_at(position)


## World-space center of [param cell] at height [param y].
static func get_cell_center(cell: Vector2i, y: float = 0.0) -> Vector3:
	var center: Vector2 = BuildGrid.get_tile_center(cell)
	return Vector3(center.x, y, center.y)


## True when two cells share a full tile edge (4-connected, not diagonal-only).
static func are_cells_edge_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1


## True when every consecutive pair in [param cells] is edge-adjacent and no
## cell repeats.
static func is_contiguous_path(cells: Array[Vector2i]) -> bool:
	var seen: Dictionary = {}
	for index: int in range(cells.size()):
		var cell: Vector2i = cells[index]
		if seen.has(cell):
			return false
		seen[cell] = true
		if index > 0 and not are_cells_edge_adjacent(cells[index - 1], cell):
			return false
	return true


## Deterministic 4-connected tile path from [param start_cell] to
## [param end_cell], inclusive, capped to [param max_segments] cells. Straight
## runs produce |delta| + 1 cells; diagonal runs step one axis at a time
## (staircase supercover, X step wins exact ties) so every step shares an edge.
static func build_tile_path(
	start_cell: Vector2i,
	end_cell: Vector2i,
	max_segments: int = MAX_SEGMENTS
) -> Array[Vector2i]:
	var limit: int = maxi(max_segments, 1)
	var cells: Array[Vector2i] = [start_cell]
	if start_cell == end_cell:
		return cells
	var delta_x: int = end_cell.x - start_cell.x
	var delta_z: int = end_cell.y - start_cell.y
	var abs_x: int = absi(delta_x)
	var abs_z: int = absi(delta_z)
	var step_x: int = signi(delta_x)
	var step_z: int = signi(delta_z)
	var current: Vector2i = start_cell
	var steps_x: int = 0
	var steps_z: int = 0
	while current != end_cell and cells.size() < limit:
		var choose_x: bool = false
		if current.x == end_cell.x:
			choose_x = false
		elif current.y == end_cell.y:
			choose_x = true
		elif abs_z == 0:
			choose_x = true
		elif abs_x == 0:
			choose_x = false
		else:
			# Compare exact boundary entry times (2*k+1) / (2*|delta|):
			# (2*steps_x+1) * |dz| <= (2*steps_z+1) * |dx| steps X first.
			choose_x = (2 * steps_x + 1) * abs_z <= (2 * steps_z + 1) * abs_x
		if choose_x:
			current.x += step_x
			steps_x += 1
		else:
			current.y += step_z
			steps_z += 1
		cells.append(current)
	return cells


## Tile path covered by a drag from [param start] to [param end]: both points
## snap to their nearest tile cells first, then [method build_tile_path] runs.
static func plan_cells(
	start: Vector3, end: Vector3, max_segments: int = MAX_SEGMENTS
) -> Array[Vector2i]:
	return build_tile_path(get_tile_at(start), get_tile_at(end), max_segments)


## Number of tile wall cells a drag covers (start and end cells inclusive),
## clamped to [1, max_segments]. The [param _spacing] argument is kept for
## compatibility with older callers; tile walls are always 1.1 m cells.
static func get_segment_count(
	start: Vector3, end: Vector3, _spacing: float, max_segments: int = MAX_SEGMENTS
) -> int:
	if not is_finite(start.x) or not is_finite(start.z) or not is_finite(end.x) or not is_finite(end.z):
		return 1
	return plan_cells(start, end, maxi(max_segments, 1)).size()


## Tile centers for the drag from [param start] to [param end] (XZ tile
## centers; y copied from the start point, callers re-anchor to terrain).
static func plan_centers(
	start: Vector3, end: Vector3, _spacing: float, max_segments: int = MAX_SEGMENTS
) -> Array[Vector3]:
	var centers: Array[Vector3] = []
	for cell: Vector2i in plan_cells(start, end, max_segments):
		centers.append(get_cell_center(cell, start.y))
	return centers


## Wraps a free-placement yaw into [-PI, PI) radians. Non-finite values fall
## back to 0.
static func normalize_free_yaw(yaw: float) -> float:
	if not is_finite(yaw):
		return 0.0
	var wrapped: float = fposmod(yaw + PI, TAU) - PI
	if wrapped >= PI:
		wrapped -= TAU
	return wrapped


## Full Godot rotation.y that aligns a structure's local +X axis with the XZ
## direction [param direction], wrapped into [-PI, PI).
static func get_free_yaw_for_direction(direction: Vector2) -> float:
	if not is_finite(direction.x) or not is_finite(direction.y):
		return 0.0
	if direction.length_squared() <= 0.000001:
		return 0.0
	return normalize_free_yaw(atan2(-direction.y, direction.x))


## Deterministic free-angle straight segments from [param start] to
## [param end], inclusive, evenly distributed with center spacing never above
## the requested spacing. Spacing is honored up to [constant MAX_CHAIN_SPACING]
## (2.2 m; stone walls/gates and bridges/ditches, wooden walls pass 1.1 m).
## Non-positive/non-finite
## or oversized (> 2.2 m legacy sparse) requests fall back to
## [constant DEFAULT_SPACING] (1.1 m); tiny values clamp to [constant MIN_SPACING].
## Each entry is {"center": Vector3, "yaw": float} with full rotation.y aligning
## local +X with the drag direction. Capped to [param max_segments] entries.
static func plan_free_segments(
	start: Vector3, end: Vector3, spacing: float, max_segments: int = MAX_SEGMENTS
) -> Array[Dictionary]:
	var limit: int = maxi(max_segments, 1)
	var delta := Vector2(end.x - start.x, end.z - start.z)
	var yaw: float = get_free_yaw_for_direction(delta)
	if not start.is_finite() or not end.is_finite():
		return []
	var effective_spacing: float = spacing
	if not is_finite(effective_spacing) or effective_spacing <= 0.0:
		effective_spacing = DEFAULT_SPACING
	elif effective_spacing > MAX_CHAIN_SPACING + 0.0001:
		effective_spacing = DEFAULT_SPACING
	effective_spacing = clampf(effective_spacing, MIN_SPACING, MAX_CHAIN_SPACING)
	var distance: float = delta.length()
	var result: Array[Dictionary] = []
	if distance <= 0.0001 or limit == 1:
		result.append({"center": start, "yaw": yaw})
		return result
	var steps: int = maxi(1, int(ceil(distance / effective_spacing - 0.0001)))
	steps = mini(steps, limit - 1)
	for index: int in range(steps + 1):
		var t: float = float(index) / float(steps)
		result.append({
			"center": Vector3(
				lerpf(start.x, end.x, t),
				lerpf(start.y, end.y, t),
				lerpf(start.z, end.z, t)
			),
			"yaw": yaw,
		})
	return result


## Folds an arbitrary yaw into the symmetric range of a square 1x1 tile
## footprint: [0, PI/2) radians (0..90 degrees). A square tile rotated by 90
## degrees covers the exact same cell as 0 degrees. Legacy tile helper.
static func normalize_wall_yaw(yaw: float) -> float:
	if not is_finite(yaw):
		return 0.0
	return fposmod(yaw, PI * 0.5)


## Rounds [param yaw] to the nearest right angle (0 or PI/2 radians). Tile
## wall lines use only axis-aligned yaws so a 1x1 cell never rotates diagonally
## into neighbouring cells; callers may fold PI/2 to 0 for the square cell.
static func normalize_tile_yaw(yaw: float) -> float:
	if not is_finite(yaw):
		return 0.0
	var quarter: int = int(floor(yaw / (PI * 0.5) + 0.5))
	return 0.0 if posmod(quarter, 2) == 0 else PI * 0.5


## Yaw (rotation.y) that aligns a wall's local X edge with the XZ direction
## [param direction], folded into [0, 90) degrees for the square footprint.
static func get_yaw_for_direction(direction: Vector2) -> float:
	if direction.length_squared() <= 0.000001:
		return 0.0
	return normalize_wall_yaw(atan2(-direction.y, direction.x))


## Yaw for the drag from [param start] to [param end] (line direction helper).
static func get_line_yaw(start: Vector3, end: Vector3) -> float:
	return get_yaw_for_direction(Vector2(end.x - start.x, end.z - start.z))


## Axis-aligned yaw (0 for an X step, PI/2 for a Z step) for a tile step.
## Never returns a diagonal angle, so 1x1 tile coverage is preserved.
static func get_tile_step_yaw(from_cell: Vector2i, to_cell: Vector2i) -> float:
	var delta: Vector2i = to_cell - from_cell
	if delta.x != 0 and delta.y == 0:
		return 0.0
	if delta.y != 0 and delta.x == 0:
		return PI * 0.5
	return 0.0


## Axis-aligned yaw for cell [param index] of a tile path: aligned with the
## outgoing edge when present, otherwise the incoming edge. Square 1x1 walls
## stay axis-aligned so neighbouring cells never overlap or leave gaps.
static func get_cell_yaw(cells: Array[Vector2i], index: int) -> float:
	if index < 0 or index >= cells.size() or cells.size() < 2:
		return 0.0
	if index + 1 < cells.size():
		return get_tile_step_yaw(cells[index], cells[index + 1])
	return get_tile_step_yaw(cells[index - 1], cells[index])


## Planned tile wall segments for one drag: each entry is
## {"cell": Vector2i, "center": Vector3, "yaw": float}. Centers sit on tile
## centers (1.1 m apart along straight runs) and yaw is axis-aligned (0/90)
## along the path tangent, never diagonal.
static func plan_segments(
	start: Vector3, end: Vector3, _spacing: float, max_segments: int = MAX_SEGMENTS
) -> Array[Dictionary]:
	var cells: Array[Vector2i] = plan_cells(start, end, max_segments)
	var result: Array[Dictionary] = []
	for index: int in range(cells.size()):
		var cell: Vector2i = cells[index]
		result.append({
			"cell": cell,
			"center": get_cell_center(cell, start.y),
			"yaw": get_cell_yaw(cells, index),
		})
	return result


## Builds one descriptor for [method find_wall_snap] /
## [method find_wall_gate_pair]. Schema: {"position": Vector3 (world XZ
## center; Y ignored), "yaw": float (rotation.y, local +X = wall line axis),
## "footprint": Vector2 (local X length along the line, local Z thickness)}.
## Network/local callers may add arbitrary metadata keys; geometry helpers
## only read position/yaw/footprint. Non-anchor descriptors (bridges/ditches/
## ordinary buildings) must be filtered out by the caller; defensive towers are
## valid descriptors with their 2.2 m square footprint.
static func make_wall_snap_descriptor(
	position: Vector3, yaw: float, footprint: Vector2
) -> Dictionary:
	return {"position": position, "yaw": normalize_free_yaw(yaw), "footprint": footprint}


## Deterministic snap of a wall/gate/defensive-tower placement to nearby
## existing walls/gates/towers. [param existing_wall_descriptors] is an Array
## of descriptor Dictionaries (see [method make_wall_snap_descriptor]);
## bridges/ditches/ordinary buildings must be excluded. Candidate snap targets
## per existing descriptor (aligned axis/yaw, flush edges): continuing either
## end of the line (walls snap flush to tower ends and towers flush to wall
## ends), or a perpendicular T/branch against either long side (flush to a
## perpendicular wall face or tower side). The nearest target within 0.8 *
## candidate spacing wins; ties keep descriptor order. Returns {snapped: bool,
## position: Vector3, yaw: float}; when snapped is false the input
## position/yaw is preserved (yaw wrapped into [-PI, PI)). Pure and
## side-effect free.
static func find_wall_snap(
	definition: Variant,
	position: Vector3,
	yaw: float,
	existing_wall_descriptors: Array
) -> Dictionary:
	var requested_yaw: float = normalize_free_yaw(yaw)
	var result: Dictionary = {"snapped": false, "position": position, "yaw": requested_yaw}
	if definition == null or not is_snap_anchor(definition) or not position.is_finite():
		return result
	var footprint: Vector2 = _read_footprint(definition)
	if footprint.x <= 0.0 or footprint.y <= 0.0:
		footprint = Vector2(DEFAULT_SPACING, DEFAULT_SPACING)
	var snap_radius: float = maxf(get_segment_spacing(definition), MIN_SPACING) * WALL_SNAP_RADIUS_FACTOR
	var cand_half_x: float = absf(footprint.x) * 0.5
	var best_distance: float = INF
	var best_position: Vector3 = position
	var best_yaw: float = requested_yaw
	var input_xz := Vector2(position.x, position.z)
	for raw_descriptor: Variant in existing_wall_descriptors:
		if not (raw_descriptor is Dictionary):
			continue
		var descriptor: Dictionary = raw_descriptor as Dictionary
		var other: Vector3 = _descriptor_position(descriptor)
		var other_footprint: Vector2 = _descriptor_footprint(descriptor)
		if not other.is_finite() or other_footprint.x <= 0.0 or other_footprint.y <= 0.0:
			continue
		var other_yaw: float = normalize_free_yaw(_descriptor_yaw(descriptor))
		var axis := Vector2(cos(other_yaw), -sin(other_yaw))
		var side := Vector2(sin(other_yaw), cos(other_yaw))
		var other_half_x: float = absf(other_footprint.x) * 0.5
		var other_half_z: float = absf(other_footprint.y) * 0.5
		var other_xz := Vector2(other.x, other.z)
		# End-to-end continuation targets (two ends) and T/branch side targets
		# (perpendicular candidate flush against either long face).
		var targets: Array[Dictionary] = [
			{
				"center": other_xz + axis * (other_half_x + cand_half_x),
				"yaw": other_yaw,
			},
			{
				"center": other_xz - axis * (other_half_x + cand_half_x),
				"yaw": other_yaw,
			},
			{
				"center": other_xz + side * (other_half_z + cand_half_x),
				"yaw": get_free_yaw_for_direction(side),
			},
			{
				"center": other_xz - side * (other_half_z + cand_half_x),
				"yaw": get_free_yaw_for_direction(-side),
			},
		]
		for target: Dictionary in targets:
			var target_xz: Vector2 = target["center"] as Vector2
			var distance: float = input_xz.distance_to(target_xz)
			if distance > snap_radius + 0.0001 or distance >= best_distance:
				continue
			best_distance = distance
			best_position = Vector3(target_xz.x, position.y, target_xz.y)
			best_yaw = _closest_equivalent_yaw(float(target["yaw"]), requested_yaw)
	if is_finite(best_distance):
		return {"snapped": true, "position": best_position, "yaw": best_yaw}
	return result


## Returns the descriptor of the nearest collinear, flush wall neighbor of
## [param selected_descriptor] on [param side] (+1 = local +X / ahead, -1 =
## local -X / behind), or {} when none matches. A neighbor is flush or
## overlapping: its center lies between [constant WALL_JOIN_MIN_ALONG_FACTOR]
## of the flush distance and the flush distance plus join tolerance (dragged
## lines space segments evenly below the footprint width); the nearest one
## along the axis wins. Handles mixed widths via footprint local-X half
## extents; parallel axes within [constant WALL_JOIN_AXIS_ALIGN_DOT] are
## accepted. Pure geometry.
static func find_collinear_wall_neighbor(
	selected_descriptor: Dictionary, candidate_descriptors: Array, side: float
) -> Dictionary:
	if side == 0.0 or not is_finite(side):
		return {}
	var selected_pos: Vector3 = _descriptor_position(selected_descriptor)
	var selected_footprint: Vector2 = _descriptor_footprint(selected_descriptor)
	if not selected_pos.is_finite() or selected_footprint.x <= 0.0 or selected_footprint.y <= 0.0:
		return {}
	var selected_yaw: float = normalize_free_yaw(_descriptor_yaw(selected_descriptor))
	var axis := Vector2(cos(selected_yaw), -sin(selected_yaw))
	var lateral_axis := Vector2(-axis.y, axis.x)
	var sign_side: float = 1.0 if side > 0.0 else -1.0
	var selected_half_x: float = absf(selected_footprint.x) * 0.5
	var best: Dictionary = {}
	var best_error: float = INF
	for raw_candidate: Variant in candidate_descriptors:
		if not (raw_candidate is Dictionary):
			continue
		var candidate: Dictionary = raw_candidate as Dictionary
		var candidate_pos: Vector3 = _descriptor_position(candidate)
		var candidate_footprint: Vector2 = _descriptor_footprint(candidate)
		if (
			not candidate_pos.is_finite()
			or candidate_footprint.x <= 0.0 or candidate_footprint.y <= 0.0
		):
			continue
		var candidate_yaw: float = normalize_free_yaw(_descriptor_yaw(candidate))
		var candidate_axis := Vector2(cos(candidate_yaw), -sin(candidate_yaw))
		if absf(axis.dot(candidate_axis)) < WALL_JOIN_AXIS_ALIGN_DOT:
			continue
		var delta := Vector2(candidate_pos.x - selected_pos.x, candidate_pos.z - selected_pos.z)
		var along: float = delta.dot(axis) * sign_side
		var lateral: float = absf(delta.dot(lateral_axis))
		if along <= 0.0:
			continue
		var expected: float = selected_half_x + absf(candidate_footprint.x) * 0.5
		# Dragged free-angle lines space segments evenly at <= the footprint
		# width, so neighbors may overlap (closer than flush) but never leave a
		# gap beyond the join tolerance; the nearest segment along the axis wins.
		if along > expected + WALL_JOIN_POSITION_TOLERANCE + 0.0001:
			continue
		if along < expected * WALL_JOIN_MIN_ALONG_FACTOR:
			continue
		if lateral > WALL_JOIN_POSITION_TOLERANCE + 0.0001:
			continue
		var error: float = along + lateral
		if error < best_error:
			best_error = error
			best = candidate
	return best


## Ordered wall->gate pair candidates around [param selected_descriptor].
## [param descriptors] are all alive wall/gate descriptors (any owner/state);
## [param neighbor_reason] is called with each geometric collinear neighbor
## descriptor and returns &"" when it is an eligible absorbed neighbor, else a
## rejection reason. Any line of >= 2 adjacent walls can host a gate: pairs
## keeping a wall on both outer ends (interior of the line) are listed first,
## then line-end pairs; within a group local +X precedes -X. Returns
## {candidates: Array[{neighbor: Dictionary, center: Vector3, interior: bool}],
## first_reason: StringName}. Pure geometry shared by server and HUD mirror.
static func collect_gate_pair_candidates(
	selected_descriptor: Dictionary, descriptors: Array, neighbor_reason: Callable
) -> Dictionary:
	var interior: Array[Dictionary] = []
	var end_pairs: Array[Dictionary] = []
	var first_reason: StringName = &""
	var selected_position: Vector3 = _descriptor_position(selected_descriptor)
	for side: float in [1.0, -1.0]:
		var neighbor: Dictionary = find_collinear_wall_neighbor(selected_descriptor, descriptors, side)
		if neighbor.is_empty():
			continue
		var reason: StringName = neighbor_reason.call(neighbor) as StringName
		if reason != &"":
			if first_reason == &"":
				first_reason = reason
			continue
		var neighbor_pos: Vector3 = _descriptor_position(neighbor)
		var is_interior: bool = (
			not find_collinear_wall_neighbor(selected_descriptor, descriptors, -side).is_empty()
			and not find_collinear_wall_neighbor(neighbor, descriptors, side).is_empty()
		)
		var candidate: Dictionary = {
			"neighbor": neighbor, "interior": is_interior,
			"center": Vector3(
				(selected_position.x + neighbor_pos.x) * 0.5, selected_position.y,
				(selected_position.z + neighbor_pos.z) * 0.5
			),
		}
		if is_interior:
			interior.append(candidate)
		else:
			end_pairs.append(candidate)
	var candidates: Array[Dictionary] = []
	candidates.append_array(interior)
	candidates.append_array(end_pairs)
	if candidates.is_empty() and first_reason == &"":
		first_reason = (
			&"wall_pair_not_collinear" if _has_touching_wall(selected_descriptor, descriptors)
			else &"wall_neighbor_missing"
		)
	return {"candidates": candidates, "first_reason": first_reason}


## Pure geometry for upgrading a wall into a two-wall gate. [param
## neighbor_descriptors] must contain only walls eligible as the absorbed
## neighbor (caller validates alive/completed/owner/tier); [param
## support_descriptors] are all alive wall/gate descriptors. Any two adjacent
## collinear walls may pair (line ends included, so 2- and 3-wall lines can
## hold a gate); interior pairs keeping a wall on both outer ends are
## preferred, then local +X before -X. Returns {ok: bool, reason: StringName,
## neighbor: Dictionary, center: Vector3, yaw: float}. Reasons:
## &"wall_pair_not_collinear", &"wall_neighbor_missing" or &"ok".
static func find_wall_gate_pair(
	selected_position: Vector3,
	selected_yaw: float,
	selected_footprint: Vector2,
	neighbor_descriptors: Array,
	support_descriptors: Array
) -> Dictionary:
	var selected: Dictionary = make_wall_snap_descriptor(
		selected_position, selected_yaw, selected_footprint
	)
	var eligible: Array = neighbor_descriptors
	var all_descriptors: Array = support_descriptors.duplicate()
	for raw: Variant in neighbor_descriptors:
		if not all_descriptors.has(raw):
			all_descriptors.append(raw)
	var picked: Dictionary = collect_gate_pair_candidates(
		selected, all_descriptors,
		func(neighbor: Dictionary) -> StringName:
			return &"" if eligible.has(neighbor) else &"wall_neighbor_missing"
	)
	var candidates: Array = picked["candidates"] as Array
	if not candidates.is_empty():
		var best: Dictionary = candidates[0] as Dictionary
		return {
			"ok": true,
			"reason": &"ok",
			"neighbor": best["neighbor"],
			"center": best["center"],
			"yaw": normalize_free_yaw(selected_yaw),
		}
	if _has_touching_wall(selected, support_descriptors):
		return {
			"ok": false, "reason": &"wall_pair_not_collinear", "neighbor": {},
			"center": selected_position, "yaw": normalize_free_yaw(selected_yaw),
		}
	return {
		"ok": false, "reason": &"wall_neighbor_missing", "neighbor": {},
		"center": selected_position, "yaw": normalize_free_yaw(selected_yaw),
	}


static func _has_touching_wall(
	selected_descriptor: Dictionary, support_descriptors: Array
) -> bool:
	var position: Vector3 = _descriptor_position(selected_descriptor)
	var footprint: Vector2 = _descriptor_footprint(selected_descriptor)
	var yaw: float = _descriptor_yaw(selected_descriptor)
	if not position.is_finite() or footprint.x <= 0.0 or footprint.y <= 0.0:
		return false
	var selected_obb: Dictionary = FootprintCollision.make_obb(
		Vector2(position.x, position.z), footprint, normalize_free_yaw(yaw)
	)
	for raw_candidate: Variant in support_descriptors:
		if not (raw_candidate is Dictionary):
			continue
		var candidate: Dictionary = raw_candidate as Dictionary
		var candidate_pos: Vector3 = _descriptor_position(candidate)
		var candidate_footprint: Vector2 = _descriptor_footprint(candidate)
		if not candidate_pos.is_finite() or candidate_footprint.x <= 0.0 or candidate_footprint.y <= 0.0:
			continue
		if (
			candidate_pos.distance_squared_to(position) <= 0.000001
			and candidate_footprint.is_equal_approx(footprint)
		):
			continue
		var candidate_obb: Dictionary = FootprintCollision.make_obb(
			Vector2(candidate_pos.x, candidate_pos.z), candidate_footprint,
			normalize_free_yaw(_descriptor_yaw(candidate))
		)
		if FootprintCollision.obb_overlap(selected_obb, candidate_obb, WALL_PAIR_TOUCH_SLOP):
			return true
	return false


static func _closest_equivalent_yaw(base_yaw: float, requested_yaw: float) -> float:
	var first: float = normalize_free_yaw(base_yaw)
	var second: float = normalize_free_yaw(base_yaw + PI)
	var first_diff: float = absf(wrapf(first - requested_yaw, -PI, PI))
	var second_diff: float = absf(wrapf(second - requested_yaw, -PI, PI))
	return first if first_diff <= second_diff else second


static func _descriptor_position(descriptor: Dictionary) -> Vector3:
	var raw: Variant = descriptor.get("position", descriptor.get("center", Vector3.INF))
	if raw is Vector3:
		return raw as Vector3
	return Vector3.INF


static func _descriptor_yaw(descriptor: Dictionary) -> float:
	var raw: Variant = descriptor.get("yaw", 0.0)
	if raw is float or raw is int:
		return float(raw)
	return 0.0


static func _descriptor_footprint(descriptor: Dictionary) -> Vector2:
	var raw: Variant = descriptor.get("footprint", Vector2.ZERO)
	if raw is Vector2:
		return raw as Vector2
	return Vector2.ZERO


static func _read_bridge(definition: Variant) -> bool:
	if definition is Object:
		return bool((definition as Object).get("is_bridge"))
	if definition is Dictionary:
		return bool((definition as Dictionary).get("is_bridge", false))
	return false


static func _read_ditch(definition: Variant) -> bool:
	if definition is Object:
		return bool((definition as Object).get("is_ditch"))
	if definition is Dictionary:
		return bool((definition as Dictionary).get("is_ditch", false))
	return false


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
