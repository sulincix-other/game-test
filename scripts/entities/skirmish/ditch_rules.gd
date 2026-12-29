class_name DitchRules
extends RefCounted
## Pure geometry and connectivity rules for player-dug ditches.
##
## Ditches are free-placed chainable neutral earthworks (like wooden bridges):
## completed segments block land until a completed wooden bridge deck covers
## them. A connected component of completed ditch footprints fills with water
## when any member touches a static navigable water body (lake, pond or ocean;
## rivers never fill ditches). Filled segments expose a narrow navigable channel
## for ships, while bridges over them still block ships by footprint.

## Center-to-center / footprint contact tolerance for water propagation.
const CONNECT_TOLERANCE: float = 0.2
## Signed static-water distance within which a ditch counts as touching water.
const WATER_TOUCH_TOLERANCE: float = 0.05
## Half-width (local Z) of the navigable water channel carved through a filled
## ditch. Footprint is 2.2 x 2.2 m, so 0.3 m earthen banks remain each side.
const CHANNEL_HALF_WIDTH: float = 0.8
## Local +X extension of the ship-navigable channel beyond each segment end so
## shoreline segments reach past the 0.85 m global ship water margin into static
## navigable water and route grid cells connect without a gap.
const CHANNEL_EXTEND: float = 1.0
## Center may overlap static water by at most this depth (shoreline start);
## deeper static water is rejected at placement.
const SHORE_DEPTH_LIMIT: float = 0.35
## Surface offset above the ditch ground anchor shared with DitchModel. Sits
## above the terrain-conforming building ground patch (0.085 m lift) and the
## model's trench bed so the water plane never z-fights or hides underneath.
const WATER_SURFACE_OFFSET: float = 0.20
## Sample grid resolution across a ditch footprint for water-contact tests.
const WATER_SAMPLE_STEPS: int = 5


## True for ditch definitions (BuildingDefinition or plain Dictionary).
static func is_ditch_definition(definition: Variant) -> bool:
	if definition == null:
		return false
	if definition is Object:
		return bool((definition as Object).get("is_ditch"))
	if definition is Dictionary:
		return bool((definition as Dictionary).get("is_ditch", false))
	return false


## Full footprint OBB of a ditch segment at [param position] / [param yaw].
static func footprint_obb(
	position: Vector3, footprint: Vector2, yaw: float
) -> Dictionary:
	return FootprintCollision.make_obb(Vector2(position.x, position.z), footprint, yaw)


## Navigable channel OBB of a filled ditch: footprint length along local +X
## extended by [constant CHANNEL_EXTEND] at both ends, narrowed across local Z
## to [constant CHANNEL_HALF_WIDTH] * 2.
static func channel_obb(
	position: Vector3, footprint: Vector2, yaw: float
) -> Dictionary:
	var size := Vector2(absf(footprint.x) + CHANNEL_EXTEND * 2.0, CHANNEL_HALF_WIDTH * 2.0)
	return FootprintCollision.make_obb(Vector2(position.x, position.z), size, yaw)


## Appends a ditch channel OBB (grown by [param margin]) to a flat OBB array in
## RouteBlockMask stride-8 layout.
static func append_channel_obb(
	flat: PackedFloat32Array, building: BuildingEntity, margin: float = 0.0
) -> void:
	if building == null or building.definition == null:
		return
	var footprint: Vector2 = building.definition.footprint
	var yaw: float = building.get_yaw()
	var angle: float = yaw if is_finite(yaw) else 0.0
	var c: float = cos(angle)
	var s: float = sin(angle)
	var half := Vector2(
		absf(footprint.x) * 0.5 + CHANNEL_EXTEND + margin, CHANNEL_HALF_WIDTH + margin
	)
	var ac: float = absf(c)
	var as_: float = absf(s)
	flat.append(building.global_position.x)
	flat.append(building.global_position.z)
	flat.append(half.x)
	flat.append(half.y)
	flat.append(c)
	flat.append(s)
	flat.append(half.x * ac + half.y * as_)
	flat.append(half.x * as_ + half.y * ac)


## True when two ditch footprints overlap or are separated by at most
## [param tolerance] metres. FootprintCollision treats positive gap as required
## clearance, so passing +tolerance counts touching/near-touching as connected.
static func obbs_connected(a: Dictionary, b: Dictionary, tolerance: float = CONNECT_TOLERANCE) -> bool:
	return FootprintCollision.obb_overlap(a, b, maxf(tolerance, 0.0))


## True when any sampled point of [param obb] lies in / touches static
## navigable still water (lake, pond or ocean; rivers ignored).
static func obb_touches_navigable_water(map_definition: MapDefinition, obb: Dictionary) -> bool:
	if map_definition == null:
		return false
	if not map_definition.has_water():
		return false
	var half: Vector2 = obb["half"] as Vector2
	var steps: int = maxi(WATER_SAMPLE_STEPS, 2)
	for iz: int in range(steps):
		var lz: float = lerpf(-half.y, half.y, float(iz) / float(steps - 1))
		for ix: int in range(steps):
			var lx: float = lerpf(-half.x, half.x, float(ix) / float(steps - 1))
			var world_point: Vector2 = FootprintCollision.to_world(obb, Vector2(lx, lz))
			if TerrainShape.water_distance(map_definition, world_point.x, world_point.y) <= WATER_TOUCH_TOLERANCE:
				return true
	return false


## Recomputes water fill for every ditch from scratch.
## [param ditches] is a list of dictionaries with keys:
##   "id": int entity id, "obb": Dictionary footprint OBB, "completed": bool.
## Returns {entity_id: bool} where true means the ditch is water-filled.
## Unfinished sites are always dry. Connected components of completed
## footprints fill only when at least one member touches navigable water.
static func compute_filled_flags(
	entries: Array[Dictionary], map_definition: MapDefinition
) -> Dictionary:
	var result: Dictionary = {}
	var completed_indices: Array[int] = []
	for index: int in range(entries.size()):
		var entry: Dictionary = entries[index]
		var entity_id: int = int(entry.get("id", 0))
		result[entity_id] = false
		if bool(entry.get("completed", false)):
			completed_indices.append(index)
	var visited: Dictionary = {}
	for start_index: int in completed_indices:
		if visited.has(start_index):
			continue
		var component: Array[int] = []
		var touches_water: bool = false
		var queue: Array[int] = [start_index]
		visited[start_index] = true
		while not queue.is_empty():
			var current: int = queue.pop_front()
			component.append(current)
			var current_obb: Dictionary = entries[current]["obb"] as Dictionary
			if not touches_water and obb_touches_navigable_water(map_definition, current_obb):
				touches_water = true
			for other_index: int in completed_indices:
				if visited.has(other_index):
					continue
				var other_obb: Dictionary = entries[other_index]["obb"] as Dictionary
				if obbs_connected(current_obb, other_obb):
					visited[other_index] = true
					queue.append(other_index)
		if touches_water:
			for member_index: int in component:
				result[int(entries[member_index].get("id", 0))] = true
	return result


## True when at least one footprint sample (center + 8 edge/corner points)
## lies outside gameplay water. Ditches must not be placed entirely in water.
static func footprint_has_land(
	map_definition: MapDefinition, position: Vector3, footprint: Vector2, yaw: float = 0.0
) -> bool:
	if map_definition == null:
		return true
	var half: Vector2 = footprint * 0.5
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	var locals: Array[Vector2] = [
		Vector2.ZERO,
		Vector2(-half.x, -half.y), Vector2(0.0, -half.y), Vector2(half.x, -half.y),
		Vector2(-half.x, 0.0), Vector2(half.x, 0.0),
		Vector2(-half.x, half.y), Vector2(0.0, half.y), Vector2(half.x, half.y),
	]
	for local: Vector2 in locals:
		var wx: float = position.x + local.x * c + local.y * s
		var wz: float = position.z - local.x * s + local.y * c
		if not TerrainShape.is_water(map_definition, wx, wz, 0.0):
			return true
	return false


## Surface Y of a ditch's water plane for the given ground anchor.
static func water_surface_y(anchor_y: float) -> float:
	return anchor_y + WATER_SURFACE_OFFSET
