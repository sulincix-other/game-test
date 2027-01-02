class_name SkirmishPlacementService
extends RefCounted
## Placement validation, terrain sampling caches and spawn-point selection
## for [SkirmishWorld]. Pure spatial validation around the owning world state.

var _world: SkirmishWorld = null
## Static per-map placement caches (terrain result nested by exact footprint
## Vector2 -> exact Vector4(x, z, yaw, flags) and footprint sample offsets
## keyed by footprint/yaw). No rounded string keys.
var _building_terrain_cache: Dictionary = {}
var _building_terrain_cache_map: MapDefinition = null
var _footprint_offsets_cache: Dictionary = {}
## Per-map point samples `Vector2(x, z) -> Vector3` storing
## (is_water, is_blocked_mountain, slope_degrees) for placement probes.
var _terrain_sample_cache: Dictionary = {}
var _terrain_sample_cache_map: MapDefinition = null
## Reused resource-node broadphase scratch (no per-query allocation).
var _resource_query_buffer: Array[ResourceNodeEntity] = []


## Cached spatial index of building OBBs for placement queries. Rebuilt lazily
## when the world building layout revision changes; query results are identical
## to scanning every live building.
const PLACEMENT_CELL_SIZE: float = 8.0
var _building_cache_revision: int = -1
var _building_entries: Array[Dictionary] = []
var _building_cells: Dictionary = {}
var _building_query_stamp: PackedInt32Array = PackedInt32Array()
var _building_query_id: int = 0


func configure(world: SkirmishWorld) -> void:
	_world = world


## Clears per-map caches at configure() boundaries.
func reset() -> void:
	_building_terrain_cache.clear()
	_building_terrain_cache_map = null
	_footprint_offsets_cache.clear()
	_terrain_sample_cache.clear()
	_terrain_sample_cache_map = null


func placement_within_bounds(obb: Dictionary) -> bool:
	var bounds: Rect2 = _world.get_bounds()
	var rect: Rect2 = FootprintCollision.obb_bounds(obb)
	return (
		rect.position.x >= bounds.position.x - 0.001
		and rect.position.y >= bounds.position.y - 0.001
		and rect.end.x <= bounds.end.x + 0.001
		and rect.end.y <= bounds.end.y + 0.001
	)


## True when a land-unit circle at [param xz] with [param radius] overlaps the
## OBB of [param building] grown by [param clearance].
func circle_overlaps_building(
	building: BuildingEntity, xz: Vector2, radius: float, clearance: float = 0.0
) -> bool:
	if building == null or not is_instance_valid(building):
		return false
	return FootprintCollision.circle_overlap(
		_world.get_building_obb(building), xz, maxf(radius, 0.0) + maxf(clearance, 0.0)
	)


## Side-effect-free placement validation. Every building keeps the exact
## requested position and full normalized yaw (no tile grid). Walls, gates and
## defensive towers additionally snap flush to nearby walls/gates/towers via
## [WallLinePlanner.find_wall_snap]. Returns {ok, reason,
## missing_prerequisites, position, yaw}; [code]position[/code]/[code]yaw[/code]
## are the authoritative values.
func _ensure_building_placement_cache() -> void:
	var revision: int = _world._building_layout_revision
	if revision == _building_cache_revision:
		return
	_building_cache_revision = revision
	_building_entries.clear()
	_building_cells.clear()
	for other: BuildingEntity in _world._building_entities:
		if not is_instance_valid(other) or not other.is_alive():
			continue
		var obb: Dictionary = _world.get_building_obb(other)
		var bounds: Rect2 = FootprintCollision.obb_bounds(obb)
		var definition: BuildingDefinition = other.definition
		var wall_like: bool = (
			definition != null and definition.blocks_movement
			and not definition.is_bridge and not definition.is_ditch
		)
		var entry: Dictionary = {
			"building": other,
			"obb": obb,
			"bounds": bounds,
			"wall_like": wall_like,
			"tower_like": definition != null and WallLinePlanner.is_defensive_tower(definition),
			"bridge": definition != null and definition.is_bridge,
			"ditch": definition != null and definition.is_ditch,
		}
		var entry_index: int = _building_entries.size()
		_building_entries.append(entry)
		var inv: float = 1.0 / PLACEMENT_CELL_SIZE
		var min_cx: int = floori(bounds.position.x * inv)
		var max_cx: int = floori(bounds.end.x * inv)
		var min_cz: int = floori(bounds.position.y * inv)
		var max_cz: int = floori(bounds.end.y * inv)
		for cz: int in range(min_cz, max_cz + 1):
			for cx: int in range(min_cx, max_cx + 1):
				var key: int = (cx << 16) | (cz & 0xffff)
				var bucket_variant: Variant = _building_cells.get(key)
				var bucket: Array[int]
				if bucket_variant is Array:
					bucket = bucket_variant as Array[int]
				else:
					bucket = [] as Array[int]
					_building_cells[key] = bucket
				bucket.append(entry_index)
	_building_query_stamp.resize(_building_entries.size())
	_building_query_stamp.fill(0)
	_building_query_id = 0


func _placement_entries_near(obb: Dictionary) -> Array[Dictionary]:
	_ensure_building_placement_cache()
	var result: Array[Dictionary] = []
	if _building_entries.is_empty():
		return result
	_building_query_id += 1
	if _building_query_id >= 2147483000:
		_building_query_stamp.fill(0)
		_building_query_id = 1
	var stamp: int = _building_query_id
	var bounds: Rect2 = FootprintCollision.obb_bounds(obb).grow(
		SkirmishWorld.PLACEMENT_GAP + SkirmishWorld.WALL_JOIN_TOLERANCE + 0.01
	)
	var inv: float = 1.0 / PLACEMENT_CELL_SIZE
	var min_cx: int = floori(bounds.position.x * inv)
	var max_cx: int = floori(bounds.end.x * inv)
	var min_cz: int = floori(bounds.position.y * inv)
	var max_cz: int = floori(bounds.end.y * inv)
	for cz: int in range(min_cz, max_cz + 1):
		for cx: int in range(min_cx, max_cx + 1):
			var key: int = (cx << 16) | (cz & 0xffff)
			var bucket_variant: Variant = _building_cells.get(key)
			if not (bucket_variant is Array):
				continue
			for raw_index: Variant in bucket_variant as Array:
				var entry_index: int = int(raw_index)
				if entry_index < 0 or entry_index >= _building_entries.size():
					continue
				if _building_query_stamp[entry_index] == stamp:
					continue
				_building_query_stamp[entry_index] = stamp
				result.append(_building_entries[entry_index])
	return result


func can_place_building(
	player_id: int,
	building_id: StringName,
	position: Vector3,
	include_cost: bool = true,
	yaw: float = 0.0,
	skip_capability_check: bool = false,
	wall_snap_descriptors: Array = []
) -> Dictionary:
	# Internal AI placement scans pass true after one capability check per
	# building; request_build still performs the full authoritative check.
	if not skip_capability_check:
		var early: Dictionary = _world.can_build_building(player_id, building_id, false)
		if not bool(early["ok"]):
			return early
	var definition: BuildingDefinition = _world.get_building_definition(building_id)
	if not is_finite(position.x) or not is_finite(position.y) or not is_finite(position.z):
		return {"ok": false, "reason": &"out_of_bounds", "missing_prerequisites": [] as Array[StringName]}
	var resolved_position: Vector3 = position
	var resolved_yaw: float = yaw
	if definition != null and WallLinePlanner.is_snap_anchor(definition):
		var descriptors: Array = wall_snap_descriptors
		if descriptors.is_empty():
			descriptors = collect_wall_snap_descriptors()
		var wall_snap: Dictionary = WallLinePlanner.find_wall_snap(
			definition, position, _world._normalize_building_yaw(definition, yaw), descriptors
		)
		if bool(wall_snap.get("snapped", false)):
			resolved_position = wall_snap["position"] as Vector3
			resolved_yaw = float(wall_snap["yaw"])
	var snapped: Vector3 = BuildGrid.snap_for_definition(definition, resolved_position)
	var effective_yaw: float = _world._normalize_building_yaw(definition, resolved_yaw)
	var obb: Dictionary = _world._definition_obb(definition, snapped, effective_yaw)
	if not placement_within_bounds(obb):
		return {
			"ok": false, "reason": &"out_of_bounds",
			"missing_prerequisites": [] as Array[StringName],
			"position": snapped, "yaw": effective_yaw,
		}
	var terrain_reason: StringName = validate_building_terrain(
		definition, snapped, effective_yaw
	)
	if terrain_reason != &"":
		return {
			"ok": false, "reason": terrain_reason,
			"missing_prerequisites": [] as Array[StringName],
			"position": snapped, "yaw": effective_yaw,
		}
	var snap_xz := Vector2(snapped.x, snapped.z)
	var ditch_like: bool = definition.is_ditch
	var wall_like: bool = definition.blocks_movement and not definition.is_bridge and not ditch_like
	var tower_like: bool = WallLinePlanner.is_defensive_tower(definition)
	for candidate_entry: Dictionary in _placement_entries_near(obb):
		var other: BuildingEntity = candidate_entry.get("building") as BuildingEntity
		if other == null or not is_instance_valid(other) or not other.is_alive():
			continue
		var other_ditch: bool = bool(candidate_entry.get("ditch", false))
		var other_bridge: bool = bool(candidate_entry.get("bridge", false))
		var other_wall_like: bool = bool(candidate_entry.get("wall_like", false))
		var other_tower_like: bool = bool(candidate_entry.get("tower_like", false))
		var both_bridges: bool = definition.is_bridge and other_bridge
		var both_ditches: bool = ditch_like and other_ditch
		var bridge_over_ditch: bool = (definition.is_bridge and other_ditch) or (ditch_like and other_bridge)
		if (wall_like and other_wall_like) or both_bridges or both_ditches or bridge_over_ditch:
			# Free-angle chain lines distribute segments inclusively between both
			# drag endpoints, so adjacent rotated segments can overlap at arbitrary
			# spacings. Wall/gate-to-wall/gate, bridge-to-bridge, ditch-to-ditch
			# overlaps and bridges spanning ditches (either placement order) are
			# allowed; each segment still pays full cost/time and passes bounds,
			# terrain, resource and other-building checks (no free stacking).
			continue
		var other_obb: Dictionary = candidate_entry.get("obb") as Dictionary
		if (wall_like and other_tower_like) or (tower_like and other_wall_like) or (tower_like and other_tower_like):
			# Flush wall/gate/tower adjacency: touching (or small join overlap
			# within WALL_JOIN_TOLERANCE) is allowed so snapping never trips the
			# ordinary PLACEMENT_GAP clearance, while real stacking/overlap is
			# still rejected.
			if FootprintCollision.obb_overlap(obb, other_obb, -SkirmishWorld.WALL_JOIN_TOLERANCE):
				return {
					"ok": false, "reason": &"blocked",
					"missing_prerequisites": [] as Array[StringName],
					"position": snapped, "yaw": effective_yaw,
				}
			continue
		if FootprintCollision.obb_overlap(obb, other_obb, SkirmishWorld.PLACEMENT_GAP):
			return {
				"ok": false, "reason": &"blocked",
				"missing_prerequisites": [] as Array[StringName],
				"position": snapped, "yaw": effective_yaw,
			}
	# Broadphase around the candidate footprint before testing every resource
	# node: AI placement rings probe many candidates per decision and most
	# resource nodes are far outside the candidate's neighbourhood.
	var bridge_spans_water: bool = (
		definition.is_bridge
		and _bridge_footprint_spans_water(definition, snapped, effective_yaw)
	)
	if not wall_like:
		var resource_broad: Rect2 = FootprintCollision.obb_bounds(obb).grow(
			SkirmishWorld.PLACEMENT_GAP + ResourceNodeEntity.DEFAULT_SELECTION_RADIUS
		)
		var query_nodes: Array[ResourceNodeEntity] = _resource_query_buffer
		if _world.has_method("collect_resource_nodes_in_rect"):
			_world.collect_resource_nodes_in_rect(resource_broad, query_nodes, true)
		else:
			query_nodes.clear()
			query_nodes.assign(_world._resource_node_entities)
		for node: ResourceNodeEntity in query_nodes:
			if node == null or not is_instance_valid(node):
				continue
			var node_x: float = node.position.x
			var node_z: float = node.position.z
			if (
				node_x < resource_broad.position.x or node_x > resource_broad.end.x
				or node_z < resource_broad.position.y or node_z > resource_broad.end.y
			):
				continue
			if definition.is_bridge:
				# Water/shoreline bridges ignore fish shoals and land-only nodes
				# near the bank (e.g. bank trees) so chains reach shore cleanly.
				# Blocking land resource nodes (trees, rocks, bushes, wood/log
				# piles) still block an all-land bridge.
				if not node.blocks_land_movement() or bridge_spans_water:
					continue
			if ditch_like:
				# Fish shoals and other non-blocking water resources never prevent
				# digging at the shoreline; blocking land nodes (trees, rocks,
				# bushes, wood/log piles) still block ditch excavation.
				if not node.blocks_land_movement():
					continue
			if node.is_alive() and not node.is_carried():
				var node_radius: float = node.get_selection_radius()
				if FootprintCollision.circle_overlap(
					obb, Vector2(node_x, node_z), node_radius, SkirmishWorld.PLACEMENT_GAP
				):
					return {
						"ok": false, "reason": &"blocked",
						"missing_prerequisites": [] as Array[StringName],
						"position": snapped, "yaw": effective_yaw,
					}
	if include_cost:
		var cost_check: Dictionary = _world.can_build_building(player_id, building_id, true)
		if not bool(cost_check["ok"]):
			cost_check["position"] = snapped
			cost_check["yaw"] = effective_yaw
			return cost_check
	return {
		"ok": true, "reason": &"ok",
		"missing_prerequisites": [] as Array[StringName],
		"position": snapped, "yaw": effective_yaw,
	}


## Validates the footprint of a wall->gate pair conversion at the merged
## two-wall gate center/yaw: bounds, wall-center terrain rules and clearance
## from ordinary (non-wall/bridge/ditch) buildings. Walls/gates may touch or
## overlap the gate (the pair itself is replaced and outer walls butt flush).
## Returns &"" when valid, else the placement failure reason.
func validate_gate_pair_footprint(
	definition: BuildingDefinition, position: Vector3, yaw: float
) -> StringName:
	if definition == null or not position.is_finite():
		return &"out_of_bounds"
	var effective_yaw: float = _world._normalize_building_yaw(definition, yaw)
	var obb: Dictionary = _world._definition_obb(definition, position, effective_yaw)
	if not placement_within_bounds(obb):
		return &"out_of_bounds"
	var terrain_reason: StringName = validate_building_terrain(definition, position, effective_yaw)
	if terrain_reason != &"":
		return terrain_reason
	for candidate_entry: Dictionary in _placement_entries_near(obb):
		var other: BuildingEntity = candidate_entry.get("building") as BuildingEntity
		if other == null or not is_instance_valid(other) or not other.is_alive() or other.definition == null:
			continue
		if (
			bool(candidate_entry.get("wall_like", false)) or bool(candidate_entry.get("bridge", false))
			or bool(candidate_entry.get("ditch", false))
		):
			continue
		if FootprintCollision.obb_overlap(obb, candidate_entry.get("obb") as Dictionary, SkirmishWorld.PLACEMENT_GAP):
			return &"blocked"
	return &""


## Descriptors of every alive wall/gate/defensive tower building (any owner,
## construction sites included; bridges/ditches/ordinary buildings excluded)
## for [method WallLinePlanner.find_wall_snap] and client/network mirroring.
## Schema: {position: Vector3, yaw: float, footprint: Vector2}.
func collect_wall_snap_descriptors(exclude_building_id: int = 0) -> Array[Dictionary]:
	var descriptors: Array[Dictionary] = []
	for other: BuildingEntity in _world._building_entities:
		if not is_instance_valid(other) or not other.is_alive():
			continue
		if exclude_building_id > 0 and other.entity_id == exclude_building_id:
			continue
		if other.definition == null or not WallLinePlanner.is_snap_anchor(other.definition):
			continue
		descriptors.append(WallLinePlanner.make_wall_snap_descriptor(
			other.position, other.get_yaw(), other.definition.footprint
		))
	descriptors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: Vector3 = a["position"] as Vector3
		var pb: Vector3 = b["position"] as Vector3
		if not is_equal_approx(pa.x, pb.x):
			return pa.x < pb.x
		if not is_equal_approx(pa.z, pb.z):
			return pa.z < pb.z
		return float(a["yaw"]) < float(b["yaw"])
	)
	return descriptors


## Pure snap query for walls/gates/defensive towers using world descriptors
## when none are supplied. Returns WallLinePlanner.find_wall_snap()'s dictionary.
func find_wall_snap_for_definition(
	definition: BuildingDefinition,
	position: Vector3,
	yaw: float = 0.0,
	wall_descriptors: Array = []
) -> Dictionary:
	var descriptors: Array = wall_descriptors
	if descriptors.is_empty():
		descriptors = collect_wall_snap_descriptors()
	if definition != null and WallLinePlanner.is_snap_anchor(definition):
		return WallLinePlanner.find_wall_snap(definition, position, yaw, descriptors)
	return {
		"snapped": false, "position": position,
		"yaw": WallLinePlanner.normalize_free_yaw(yaw)
	}


## True when any helper of the bridge footprint (center or 8 OBB samples) lies
## on water (water-only or mixed shoreline), so land-only resource nodes near
## the bank do not block the water span. All-land bridges still reject
## blocking land resource nodes.
func _bridge_footprint_spans_water(
	definition: BuildingDefinition, position: Vector3, yaw: float
) -> bool:
	var map_definition: MapDefinition = _world.get_map_definition()
	if map_definition == null:
		return false
	if TerrainShape.is_water(map_definition, position.x, position.z, 0.0):
		return true
	for offset: Vector2 in footprint_sample_offsets(definition.footprint, yaw):
		if TerrainShape.is_water(
			map_definition, position.x + offset.x, position.z + offset.y, 0.0
		):
			return true
	return false


## World-space XZ offsets of the 8 OBB footprint samples (4 corners + 4 edge
## midpoints) for [param footprint] rotated by [param yaw].
func footprint_sample_offsets(footprint: Vector2, yaw: float) -> Array[Vector2]:
	var cache_key := Vector3(footprint.x, footprint.y, yaw)
	var cached: Variant = _footprint_offsets_cache.get(cache_key)
	if cached is Array:
		var cached_copy: Array[Vector2] = []
		cached_copy.assign(cached as Array[Vector2])
		return cached_copy
	var half: Vector2 = footprint * 0.5
	var c: float = cos(yaw)
	var sn: float = sin(yaw)
	var locals: Array[Vector2] = [
		Vector2(-half.x, -half.y), Vector2(0.0, -half.y), Vector2(half.x, -half.y),
		Vector2(-half.x, 0.0), Vector2(half.x, 0.0),
		Vector2(-half.x, half.y), Vector2(0.0, half.y), Vector2(half.x, half.y),
	]
	var offsets: Array[Vector2] = []
	for local: Vector2 in locals:
		offsets.append(Vector2(local.x * c + local.y * sn, -local.x * sn + local.y * c))
	_footprint_offsets_cache[cache_key] = offsets
	var copy: Array[Vector2] = []
	copy.assign(offsets)
	return copy


## Clears every terrain cache together when the authoritative map changes so
## building results and point samples can never mix two map definitions.
func _sync_terrain_map(map_definition: MapDefinition) -> void:
	if _building_terrain_cache_map == map_definition and _terrain_sample_cache_map == map_definition:
		return
	_building_terrain_cache.clear()
	_terrain_sample_cache.clear()
	_building_terrain_cache_map = map_definition
	_terrain_sample_cache_map = map_definition


func validate_building_terrain(
	definition: BuildingDefinition, position: Vector3, yaw: float = 0.0
) -> StringName:
	if definition == null:
		return &""
	var map_definition: MapDefinition = _world.get_map_definition()
	_sync_terrain_map(map_definition)
	var flags: int = (
		(1 if definition.is_bridge else 0)
		| (2 if definition.requires_water else 0)
		| (4 if definition.is_ditch else 0)
	)
	var footprint_cache: Dictionary
	var raw_footprint_cache: Variant = _building_terrain_cache.get(definition.footprint)
	if raw_footprint_cache is Dictionary:
		footprint_cache = raw_footprint_cache as Dictionary
	else:
		footprint_cache = {}
		_building_terrain_cache[definition.footprint] = footprint_cache
	var cache_key := Vector4(position.x, position.z, yaw, float(flags))
	var cached: Variant = footprint_cache.get(cache_key)
	if cached is StringName:
		return cached as StringName
	var result: StringName = _validate_building_terrain_uncached(
		definition, position, yaw, map_definition
	)
	footprint_cache[cache_key] = result
	return result


func _validate_building_terrain_uncached(
	definition: BuildingDefinition, position: Vector3, yaw: float,
	map_definition: MapDefinition
) -> StringName:
	var x: float = position.x
	var z: float = position.z
	var offsets: Array[Vector2] = footprint_sample_offsets(definition.footprint, yaw)
	if definition.is_ditch:
		# Ditches are buildable as long as the footprint is not entirely
		# inside water: land samples must be buildable ground (no mountain
		# core, no steep slope); water samples are skipped for terrain checks.
		if map_definition == null:
			return &""
		if not DitchRules.footprint_has_land(
			map_definition, position, definition.footprint, yaw
		):
			return &"invalid_terrain"
		var land_points: Array[Vector2] = [Vector2(x, z)]
		for offset: Vector2 in offsets:
			land_points.append(Vector2(x + offset.x, z + offset.y))
		for point: Vector2 in land_points:
			if TerrainShape.is_water(map_definition, point.x, point.y, 0.0):
				continue
			if TerrainShape.is_terrain_blocked(
				map_definition, point.x, point.y, -SkirmishWorld.MOUNTAIN_BUILDING_CLEARANCE
			):
				return &"mountain"
			if TerrainShape.get_slope_degrees(map_definition, point.x, point.y) > SkirmishWorld.MAX_BUILDING_SLOPE_DEGREES:
				return &"steep_slope"
		return &""
	if definition.is_bridge:
		# Wooden bridges are buildable on water, land or a shoreline mix. Any
		# water body (river, lake, pond, ocean) supports the deck; land samples
		# must be buildable ground (no mountain, no steep slope).
		if map_definition == null:
			return &""
		var bridge_points: Array[Vector2] = [Vector2(x, z)]
		for offset: Vector2 in offsets:
			bridge_points.append(Vector2(x + offset.x, z + offset.y))
		for point: Vector2 in bridge_points:
			var sx: float = point.x
			var sz: float = point.y
			if TerrainShape.is_terrain_blocked(
				map_definition, sx, sz, -SkirmishWorld.MOUNTAIN_BUILDING_CLEARANCE
			):
				return &"mountain"
			if TerrainShape.is_water(map_definition, sx, sz, 0.0):
				# Water samples are spanned by the deck (deep water included).
				continue
			if TerrainShape.get_slope_degrees(map_definition, sx, sz) > SkirmishWorld.MAX_BUILDING_SLOPE_DEGREES:
				return &"steep_slope"
		return &""
	if definition.blocks_movement:
		# Free-placed walls/gates: the center must sit on solid ground, but the
		# footprint edges/corners may overlap cliff edges and water banks enough
		# to seal gaps against natural terrain. Deep mountain/water centers are
		# rejected and the worker can still reach from the open side.
		if map_definition == null:
			return &""
		if TerrainShape.is_water(
			map_definition, x, z, SkirmishWorld.WALL_CENTER_WATER_INSET
		):
			return &"invalid_terrain"
		if TerrainShape.is_terrain_blocked(
			map_definition, x, z, SkirmishWorld.WALL_CENTER_MOUNTAIN_INSET
		):
			return &"mountain"
		return &""
	if definition.requires_water:
		if map_definition == null or not map_definition.has_water():
			return &"no_water"
		if TerrainShape.is_water(map_definition, x, z, -0.4):
			return &"needs_shore"
		if TerrainShape.water_distance(map_definition, x, z) > SkirmishWorld.DOCK_MAX_SHORE_DISTANCE:
			return &"needs_shore"
		if TerrainShape.water_distance(map_definition, x, z) < 0.1:
			return &"needs_shore"
		for offset: Vector2 in offsets:
			var sx: float = x + offset.x
			var sz: float = z + offset.y
			# The whole footprint must sit on the bank of any still water body
			# (lake, ponds, ocean coast), never overlap it; rivers are rejected
			# because ships cannot navigate them.
			if TerrainShape.water_distance(map_definition, sx, sz) < 0.1:
				return &"needs_shore"
			if TerrainShape.is_river(map_definition, sx, sz, 0.1):
				return &"needs_shore"
		return &""
	var has_water: bool = map_definition != null and map_definition.has_water()
	var has_features: bool = map_definition != null and map_definition.has_terrain_features()
	if not has_water and not has_features:
		return &""
	if map_definition == null:
		return &""
	_sync_terrain_map(map_definition)
	var sample_count: int = offsets.size() + 1
	var samples: Array[Vector3] = []
	samples.resize(sample_count)
	samples[0] = _placement_terrain_sample(map_definition, x, z, has_water, has_features)
	for index: int in range(offsets.size()):
		var offset: Vector2 = offsets[index]
		samples[index + 1] = _placement_terrain_sample(
			map_definition, x + offset.x, z + offset.y, has_water, has_features
		)
	if has_water:
		for sample: Vector3 in samples:
			if sample.x > 0.5:
				return &"invalid_terrain"
	if has_features:
		# Negative margin expands the mountain core by the wall/skirt clearance;
		# sample.y stores that blocked flag, sample.z stores slope degrees.
		for sample: Vector3 in samples:
			if sample.y > 0.5:
				return &"mountain"
		for sample: Vector3 in samples:
			if sample.z > SkirmishWorld.MAX_BUILDING_SLOPE_DEGREES:
				return &"steep_slope"
	return &""


func _placement_terrain_sample(
	map_definition: MapDefinition, x: float, z: float,
	has_water: bool, has_features: bool
) -> Vector3:
	var key := Vector2(x, z)
	var cached: Variant = _terrain_sample_cache.get(key)
	if cached is Vector3:
		return cached as Vector3
	var water_flag: float = 0.0
	var mountain_flag: float = 0.0
	var slope: float = 0.0
	if has_water and TerrainShape.is_water(map_definition, x, z, -0.3):
		water_flag = 1.0
	if has_features:
		if TerrainShape.is_terrain_blocked(
			map_definition, x, z, -SkirmishWorld.MOUNTAIN_BUILDING_CLEARANCE
		):
			mountain_flag = 1.0
		slope = TerrainShape.get_slope_degrees(map_definition, x, z)
	var result := Vector3(water_flag, mountain_flag, slope)
	_terrain_sample_cache[key] = result
	return result


## True when the map defines at least one still water body ships can use.
func map_has_navigable_water(map_definition: MapDefinition) -> bool:
	if map_definition == null:
		return false
	return (
		map_definition.water_radius > 0.0
		or map_definition.has_ponds()
		or map_definition.has_ocean()
	)


## Finds the nearest deterministic free navigable water point around a Dock
## for ship spawning. Works for every still water body: a lake, any pond of a
## ponds/oasis map and the ocean coast of an island/sea map. Candidate rings
## start toward the nearest shoreline and expand until a point inside navigable
## water (with ship margin) lies on the same connected water body as the Dock.
func find_naval_spawn_near_building(building: BuildingEntity) -> Vector3:
	if building == null or not is_instance_valid(building):
		return Vector3.INF
	var map_definition: MapDefinition = _world.get_map_definition()
	if not map_has_navigable_water(map_definition):
		return Vector3.INF
	var center: Vector3 = building.position
	var center_xz := Vector2(center.x, center.z)
	var shore: Vector2 = TerrainShape.nearest_water_point(map_definition, center_xz)
	var to_shore: Vector2 = shore - center_xz
	var base_angle: float = (
		0.0 if to_shore.length_squared() <= 0.0001 else atan2(to_shore.y, to_shore.x)
	)
	var water_y: float = _world.get_water_level()
	for ring: float in SkirmishWorld.NAVAL_SPAWN_RING_RADII:
		var primary: Vector3 = _find_naval_spawn_in_ring(
			center.x, center.z, ring, base_angle, shore, water_y,
			SkirmishWorld.NAVAL_SPAWN_ANGLE_STEPS
		)
		if primary != Vector3.INF:
			return primary
	var last_ring: float = SkirmishWorld.NAVAL_SPAWN_RING_RADII[
		SkirmishWorld.NAVAL_SPAWN_RING_RADII.size() - 1
	]
	var radius: float = last_ring + SkirmishWorld.NAVAL_SPAWN_FALLBACK_STEP
	while radius <= SkirmishWorld.NAVAL_SPAWN_FALLBACK_MAX_RADIUS:
		var fallback: Vector3 = _find_naval_spawn_in_ring(
			center.x, center.z, radius, base_angle, shore, water_y,
			SkirmishWorld.NAVAL_SPAWN_FALLBACK_ANGLE_STEPS
		)
		if fallback != Vector3.INF:
			return fallback
		radius += SkirmishWorld.NAVAL_SPAWN_FALLBACK_STEP
	return Vector3.INF


## Scans one ring around (center_x, center_z) in deterministic outward spiral
## order from [param base_angle] and returns the first valid free spawn point,
## or Vector3.INF.
func _find_naval_spawn_in_ring(
	center_x: float,
	center_z: float,
	ring: float,
	base_angle: float,
	shore: Vector2,
	water_y: float,
	angle_steps: int
) -> Vector3:
	for step: int in range(angle_steps):
		var half_step: int = (step + 1) / 2
		var signed_step: int = half_step if step % 2 == 1 else -half_step
		var angle: float = base_angle + TAU * float(signed_step) / float(angle_steps)
		var candidate := Vector3(
			center_x + cos(angle) * ring, water_y, center_z + sin(angle) * ring
		)
		if not _world.is_naval_water_position(
			candidate.x, candidate.z, SkirmishWorld.NAVAL_SPAWN_WATER_MARGIN
		):
			continue
		if not _naval_water_path_clear(candidate, shore):
			continue
		if not _is_naval_spawn_free(candidate):
			continue
		return candidate
	return Vector3.INF


## True when the straight segment from [param candidate] to the Dock's adjacent
## shoreline stays on navigable water (no land barrier or separate pond in
## between), ignoring the shoreline endpoint itself.
func _naval_water_path_clear(candidate: Vector3, shore: Vector2) -> bool:
	var start := Vector2(candidate.x, candidate.z)
	var delta: Vector2 = shore - start
	var distance: float = delta.length()
	if distance <= 0.05:
		return true
	var steps: int = maxi(int(ceil(distance / 0.3)), 1)
	for index: int in range(1, steps):
		var point: Vector2 = start + delta * (float(index) / float(steps))
		if not _world.is_naval_water_position(point.x, point.y, 0.0):
			return false
	return true


func _is_naval_spawn_free(candidate: Vector3) -> bool:
	if not _world.get_bounds().grow(-0.5).has_point(Vector2(candidate.x, candidate.z)):
		return false
	for unit: SkirmishUnitEntity in _world._unit_entities:
		if not is_instance_valid(unit):
			continue
		if _world._planar_distance_xz(candidate, unit.position) < SkirmishWorld.NAVAL_SPAWN_FREE_DISTANCE:
			return false
	for building: BuildingEntity in _world._building_entities:
		if not is_instance_valid(building):
			continue
		if circle_overlaps_building(building, Vector2(candidate.x, candidate.z), 0.8):
			return false
	# Resource nodes (fish shoals) are static water dressing and never block a
	# ship spawn; only real mobile entities and buildings require clearance.
	return true


func find_spawn_position(building: BuildingEntity) -> Vector3:
	var center: Vector3 = building.position
	var half: Vector2 = building.get_footprint_half_extents()
	var base_distance: float = maxf(half.x, half.y) + 1.1
	var best_candidate: Vector3 = _world._clamp_to_bounds(
		center + Vector3(base_distance, 0.0, 0.0), 0.6
	)
	var building_clear_fallback: Vector3 = Vector3.INF
	for ring: float in [1.0, 1.25, 1.5, 2.0, 2.5]:
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var offset_distance: float = base_distance * ring
			var candidate := Vector3(
				center.x + cos(angle) * offset_distance,
				center.y,
				center.z + sin(angle) * offset_distance
			)
			if is_spawn_candidate_free(candidate):
				return Vector3(
					candidate.x, _world._ground_height_at(candidate.x, candidate.z), candidate.z
				)
			if not is_finite(building_clear_fallback.x):
				var clamped_candidate: Vector3 = _world._clamp_to_bounds(candidate, 0.6)
				if _is_spawn_candidate_building_clear(clamped_candidate):
					building_clear_fallback = clamped_candidate
	if is_finite(building_clear_fallback.x):
		return Vector3(
			building_clear_fallback.x,
			_world._ground_height_at(building_clear_fallback.x, building_clear_fallback.z),
			building_clear_fallback.z
		)
	# Last resort: walk outward in wider rings until the body clears every
	# solid building footprint (never spawn inside a completed building).
	for ring_index: int in range(3, 25):
		var offset_distance: float = base_distance * float(ring_index) * 0.5
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0
			var candidate: Vector3 = _world._clamp_to_bounds(Vector3(
				center.x + cos(angle) * offset_distance,
				center.y,
				center.z + sin(angle) * offset_distance
			), 0.6)
			if _is_spawn_candidate_building_clear(candidate):
				return Vector3(
					candidate.x, _world._ground_height_at(candidate.x, candidate.z), candidate.z
				)
	return Vector3(
		best_candidate.x,
		_world._ground_height_at(best_candidate.x, best_candidate.z),
		best_candidate.z
	)


## True when a spawn point is inside dry playable bounds and clear of every
## solid wall/gate/building footprint (ignores units/resources as a fallback).
func _is_spawn_candidate_building_clear(candidate: Vector3) -> bool:
	var bounds: Rect2 = _world.get_bounds().grow(-0.6)
	if bounds.size.x <= 0.0 or not bounds.has_point(Vector2(candidate.x, candidate.z)):
		return false
	if _world.is_position_blocked_by_wall(candidate.x, candidate.z, 0.55):
		return false
	if _world.is_position_blocked_by_building(candidate.x, candidate.z, 0.55):
		return false
	if _world.is_position_blocked_by_ditch(candidate.x, candidate.z, 0.55):
		return false
	if _world.is_water_position(candidate.x, candidate.z, 0.0):
		return false
	return not _world._is_mountain_blocked(candidate.x, candidate.z, 0.5)


func is_spawn_candidate_free(candidate: Vector3) -> bool:
	var bounds: Rect2 = _world.get_bounds()
	var xz := Vector2(candidate.x, candidate.z)
	if (
		xz.x < bounds.position.x + 0.6 or xz.x > bounds.end.x - 0.6
		or xz.y < bounds.position.y + 0.6 or xz.y > bounds.end.y - 0.6
	):
		return false
	if _world.is_position_blocked_by_wall(candidate.x, candidate.z):
		return false
	if _world.is_position_blocked_by_building(candidate.x, candidate.z, 0.55):
		return false
	if _world.is_position_blocked_by_natural_obstacle(candidate.x, candidate.z, 0.55):
		return false
	if _world.is_water_position(candidate.x, candidate.z, 0.0):
		return false
	if _world._is_mountain_blocked(candidate.x, candidate.z, 0.5):
		return false
	for b: BuildingEntity in _world._building_entities:
		if not is_instance_valid(b) or not b.is_alive():
			continue
		# Rect/OBB clearance so units never spawn inside a footprint corner.
		if circle_overlaps_building(b, xz, 0.55):
			return false
	# Broadphase around the candidate: scanning all ~1,700 resource nodes per
	# candidate made unit spawns during AI training bursts multi-millisecond.
	var resource_rect := Rect2(xz.x - 2.0, xz.y - 2.0, 4.0, 4.0)
	var nearby_resources: Array[ResourceNodeEntity] = _resource_query_buffer
	_world.collect_resource_nodes_in_rect(resource_rect, nearby_resources, true)
	for n: ResourceNodeEntity in nearby_resources:
		if not is_instance_valid(n):
			continue
		if not n.is_carried() and _world._planar_distance_xz(candidate, n.position) < n.get_selection_radius() + 0.5:
			return false
	for entity: SkirmishUnitEntity in _world._unit_entities:
		if is_instance_valid(entity) and _world._planar_distance_xz(candidate, entity.position) < 0.85:
			return false
	return true
