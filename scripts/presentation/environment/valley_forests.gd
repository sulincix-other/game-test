class_name ValleyForests
extends RefCounted
## Deterministic, purely presentational forest builder for the test valley.
##
## Builds a non-colliding `Forests` container with one `Forest_<i>` sub-node per
## forest zone: decorative trees (placeholder species models when available,
## procedural fallback meshes otherwise), mossy floor patches, edge saplings and
## undergrowth (ferns, bushes, mushrooms, rocks, wildflowers, fallen logs).
## No collision shapes, physics bodies, navigation sources or gameplay rules.
## All randomness comes from a private RandomNumberGenerator seeded from the
## passed seed value and zone index, so rebuilds are reproducible.

const KNOWN_SPECIES: Array[StringName] = [&"pine", &"oak", &"birch", &"maple"]
const SPECIES_KEY_PREFIX: String = "resource.tree_"
const DEFAULT_RADIUS: float = 5.0
const EDGE_TREE_INSET: float = 0.7
const TREE_SPACING: float = 1.9
const TREE_SPACING_MIN: float = 1.62
const CHOPPABLE_CLEARANCE: float = 1.62
const SPAWN_CLEARANCE: float = 4.25
const BOUNDS_INSET: float = 1.0
const MIN_TREES: int = 10
const MAX_TREES: int = 16
const OPPOSING_SPAWN_DISTANCE_FROM_CENTER: float = 5.0
const FLOOR_OFFSET: float = 0.038
const MAX_PLACEMENT_ATTEMPTS: int = 700

const BARK_DARK: Color = Color("#46301f")
const BARK_MID: Color = Color("#65462d")
const BARK_LIGHT: Color = Color("#7d5c3a")
const BIRCH_BARK: Color = Color("#e6e2d4")
const BIRCH_FLECK: Color = Color("#3a3631")
const PINE_DEEP: Color = Color("#2a6049")
const PINE_MID: Color = Color("#2f6b50")
const PINE_LIGHT: Color = Color("#4a8a62")
const OAK_DARK: Color = Color("#427438")
const OAK_MID: Color = Color("#5f9044")
const OAK_LIGHT: Color = Color("#8fb257")
const BIRCH_DARK: Color = Color("#789646")
const BIRCH_MID: Color = Color("#98b258")
const BIRCH_LIGHT: Color = Color("#c0d17c")
const MAPLE_DARK: Color = Color("#b0532c")
const MAPLE_MID: Color = Color("#d47133")
const MAPLE_LIGHT: Color = Color("#ef9a48")
const MAPLE_GOLD: Color = Color("#f0b658")
const FLOOR_MOSS: Array[Color] = [Color("#3b5330"), Color("#2f462a"), Color("#455c33")]
const FLOOR_EARTH: Array[Color] = [Color("#4b3f2d"), Color("#3c3a27"), Color("#57472f")]
const FERN_DARK: Color = Color("#4d7d3e")
const FERN_LIGHT: Color = Color("#82ac56")
const BUSH_DARK: Color = Color("#40713a")
const BUSH_MID: Color = Color("#568a45")
const BUSH_LIGHT: Color = Color("#75a354")
const ROCK_WARM: Color = Color("#7c7466")
const ROCK_LIGHT: Color = Color("#9a907d")
const ROCK_DARK: Color = Color("#5c564c")
const MOSS: Color = Color("#5a7a3c")
const MOSS_DARK: Color = Color("#435f2d")
const STEM_COLOR: Color = Color("#d9cfb4")
const MUSHROOM_RED: Color = Color("#b9402f")
const MUSHROOM_TAN: Color = Color("#b98f5e")
const LOG_BARK: Color = Color("#6b4a30")
const LOG_WOOD: Color = Color("#d4b27c")
const FLOWER_COLORS: Array[Color] = [
	Color("#f4f1e6"), Color("#f2ce4e"), Color("#b092e0"), Color("#ef97ab"), Color("#8fb9e6"), Color("#e06452"),
]
const _ICO_RAW: Array[Vector3] = [
	Vector3(-1, 1.618, 0), Vector3(1, 1.618, 0), Vector3(-1, -1.618, 0), Vector3(1, -1.618, 0),
	Vector3(0, -1, 1.618), Vector3(0, 1, 1.618), Vector3(0, -1, -1.618), Vector3(0, 1, -1.618),
	Vector3(1.618, 0, -1), Vector3(1.618, 0, 1), Vector3(-1.618, 0, -1), Vector3(-1.618, 0, 1),
]
const _ICO_FACES: Array = [
	[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4],
	[11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8],
	[3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
]

static var _materials: Dictionary = {}


## Builds (or deterministically rebuilds) the `Forests` container under
## [param parent_node] and returns it. Reuses an existing `Forests` child by
## freeing its children first. Pure presentation: no collisions, no navigation.
static func build(parent_node: Node3D, definition: MapDefinition, zones: Array[Dictionary], choppable_positions: Array[Vector2], seed_value: int = 0, water_check: Callable = Callable()) -> Node3D:
	var container: Node3D = _acquire_container(parent_node)
	if container == null:
		return null
	container.set_meta("zone_count", 0)
	container.set_meta("tree_count", 0)
	if definition == null or zones.is_empty():
		return container
	var bounds: Rect2 = definition.playable_bounds
	var spawns: Array[Vector2] = _spawn_points(definition)
	var choppables: Array[Vector2] = _sanitize_choppables(choppable_positions)
	var built_zones: int = 0
	var built_trees: int = 0
	for index: int in range(zones.size()):
		if not (zones[index] is Dictionary):
			continue
		var zone: Dictionary = zones[index] as Dictionary
		var center: Vector2 = _read_center(zone.get("center", null))
		if center == Vector2(INF, INF):
			continue
		var radius: float = _read_radius(zone.get("radius", null))
		if radius <= 0.0:
			continue
		var species_list: Array[StringName] = _read_species(zone.get("species", null), zone.get("theme", null))
		var zone_node: Node3D = _build_zone(definition, center, radius, species_list, index, seed_value, choppables, spawns, bounds, water_check)
		zone_node.name = "Forest_%d" % index
		container.add_child(zone_node)
		built_zones += 1
		built_trees += int(zone_node.get_meta("decorative_tree_count", 0))
	container.set_meta("zone_count", built_zones)
	container.set_meta("tree_count", built_trees)
	return container


static func _acquire_container(parent_node: Node3D) -> Node3D:
	var container: Node3D = null
	if parent_node != null:
		var existing: Node = parent_node.get_node_or_null("Forests")
		if existing is Node3D:
			container = existing as Node3D
		elif existing != null:
			parent_node.remove_child(existing)
			existing.free()
	if container == null:
		container = Node3D.new()
		container.name = "Forests"
		if parent_node != null:
			parent_node.add_child(container)
	else:
		for child: Node in container.get_children():
			container.remove_child(child)
			child.free()
	container.set_meta("presentation_only", true)
	return container


static func _spawn_points(definition: MapDefinition) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var spawn: Vector2 = Vector2(definition.spawn_position.x, definition.spawn_position.z)
	points.append(spawn)
	var bounds: Rect2 = definition.playable_bounds
	var opposing: Vector2 = Vector2.ZERO
	var raw_opposing: Variant = definition.get("opposing_spawn")
	if raw_opposing is Vector3 and (raw_opposing as Vector3).length_squared() > 0.0001:
		opposing = Vector2((raw_opposing as Vector3).x, (raw_opposing as Vector3).z)
	else:
		var center: Vector2 = bounds.position + bounds.size * 0.5
		var toward: Vector2 = center - spawn
		var direction: Vector2 = toward.normalized() if toward.length_squared() > 0.0001 else Vector2.RIGHT
		opposing = center + direction * OPPOSING_SPAWN_DISTANCE_FROM_CENTER
		opposing.x = clampf(opposing.x, bounds.position.x, bounds.end.x)
		opposing.y = clampf(opposing.y, bounds.position.y, bounds.end.y)
	points.append(opposing)
	return points


static func _sanitize_choppables(raw: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for entry: Variant in raw:
		if entry is Vector2 and (entry as Vector2).is_finite():
			out.append(entry as Vector2)
	return out


static func _read_center(raw: Variant) -> Vector2:
	if raw is Vector2 and (raw as Vector2).is_finite():
		return raw as Vector2
	if raw is Vector3 and (raw as Vector3).is_finite():
		return Vector2((raw as Vector3).x, (raw as Vector3).z)
	return Vector2(INF, INF)


static func _read_radius(raw: Variant) -> float:
	if raw is float or raw is int:
		var value: float = float(raw)
		if not is_finite(value) or value <= 0.0:
			return -1.0
		return clampf(value, 1.5, 12.0)
	return DEFAULT_RADIUS


static func _normalize_species(raw: Variant) -> StringName:
	var name_value: String = ""
	if raw is StringName:
		name_value = String(raw).strip_edges().to_lower()
	elif raw is String:
		name_value = (raw as String).strip_edges().to_lower()
	elif raw is Node:
		return &""
	if name_value.is_empty():
		return &""
	var species: StringName = StringName(name_value)
	if KNOWN_SPECIES.has(species):
		return species
	return &""


static func _read_species(raw_species: Variant, raw_theme: Variant) -> Array[StringName]:
	var result: Array[StringName] = []
	if raw_species is Array:
		for entry: Variant in (raw_species as Array):
			var species: StringName = _normalize_species(entry)
			if species != &"" and not result.has(species):
				result.append(species)
	elif raw_species is PackedStringArray:
		for entry: String in (raw_species as PackedStringArray):
			var species_packed: StringName = _normalize_species(entry)
			if species_packed != &"" and not result.has(species_packed):
				result.append(species_packed)
	var theme: StringName = _normalize_species(raw_theme)
	if result.is_empty():
		result.append(theme if theme != &"" else &"pine")
	if theme != &"" and result.has(theme) and result[0] != theme:
		result.erase(theme)
		result.push_front(theme)
	if result.size() == 1:
		for candidate: StringName in KNOWN_SPECIES:
			if candidate != result[0]:
				result.append(candidate)
				break
	return result


static func _plan_zone(radius: float, species_list: Array[StringName], rng: RandomNumberGenerator) -> Dictionary:
	var primary: StringName = species_list[0]
	var secondary: StringName = species_list[1]
	var accent_pool: Array[StringName] = []
	for index: int in range(2, species_list.size()):
		accent_pool.append(species_list[index])
	if accent_pool.is_empty():
		for candidate: StringName in KNOWN_SPECIES:
			if candidate != primary and candidate != secondary:
				accent_pool.append(candidate)
	var accent: StringName = accent_pool[rng.randi_range(0, accent_pool.size() - 1)]
	var tree_count: int = clampi(roundi(radius * 2.0) + rng.randi_range(0, 2), MIN_TREES, MAX_TREES)
	var accent_count: int = 1
	if tree_count >= 13 and rng.randf() < 0.45:
		accent_count = 2
	var secondary_count: int = clampi(roundi(float(tree_count) * 0.3), 1, maxi(tree_count - accent_count - 1, 1))
	var sequence: Array[StringName] = []
	for _i: int in range(maxi(tree_count - secondary_count - accent_count, 0)):
		sequence.append(primary)
	for _i: int in range(secondary_count):
		sequence.append(secondary)
	for _i: int in range(accent_count):
		sequence.append(accent)
	for i: int in range(sequence.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: StringName = sequence[i]
		sequence[i] = sequence[j]
		sequence[j] = tmp
	var sapling_species: StringName = secondary if rng.randf() < 0.3 else primary
	var floor_count: int = rng.randi_range(4, 8) if radius >= 4.2 else rng.randi_range(4, 6)
	return {
		"primary": primary,
		"secondary": secondary,
		"accent": accent,
		"tree_count": tree_count,
		"species_sequence": sequence,
		"sapling_count": rng.randi_range(1, 3),
		"sapling_species": sapling_species,
		"floor_count": floor_count,
		"logs": rng.randi_range(1, 2),
		"ferns": 3,
		"bushes": 2,
		"mushrooms": 2,
		"rocks": 2,
		"flowers": 2,
	}


static func _build_zone(definition: MapDefinition, center: Vector2, radius: float, species_list: Array[StringName], zone_index: int, seed_value: int, choppables: Array[Vector2], spawns: Array[Vector2], bounds: Rect2, water_check: Callable) -> Node3D:
	var zone_root := Node3D.new()
	zone_root.set_meta("zone_index", zone_index)
	zone_root.set_meta("center", center)
	zone_root.set_meta("radius", radius)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_value) * 104729 + (zone_index + 1) * 7919 + 31337
	var plan: Dictionary = _plan_zone(radius, species_list, rng)
	var placed: Array[Vector2] = []
	# 1. Pick tree spots first (denser toward the centre, a few on the edge) so
	#    floor patches can cluster under the actual canopy.
	var sequence: Array[StringName] = plan.species_sequence as Array[StringName]
	var target_count: int = sequence.size()
	var pool: Array[Vector2] = _collect_tree_pool(rng, center, radius, choppables, spawns, bounds, water_check)
	var tree_spots: Array[Vector2] = []
	for candidate: Vector2 in pool:
		if tree_spots.size() >= target_count:
			break
		if _is_spaced(candidate, tree_spots, TREE_SPACING):
			tree_spots.append(candidate)
	if tree_spots.size() < target_count:
		# Tight zone: restart with farthest-point packing to fit as many trees as
		# the 1.6 m spacing allows, keeping whichever layout yields more trees.
		var airy_spots: Array[Vector2] = []
		airy_spots.assign(tree_spots)
		tree_spots.clear()
		_farthest_fill(pool, tree_spots, TREE_SPACING_MIN, target_count)
		if tree_spots.size() < airy_spots.size():
			tree_spots.assign(airy_spots)
	var tree_species: Array[StringName] = []
	for index: int in range(tree_spots.size()):
		placed.append(tree_spots[index])
		tree_species.append(sequence[index])
	# 2. Forest floor patches, clustered under where the canopy sits.
	for index: int in range(int(plan.floor_count)):
		var patch_center: Vector2 = _floor_candidate(rng, center, radius, placed)
		var patch_radius: float = rng.randf_range(1.35, 2.35) * clampf(radius / 5.0, 0.8, 1.2)
		_add_floor_patch(zone_root, definition, "Floor_%02d" % (index + 1), patch_center, patch_radius, rng)
	# 3. Decorative forest tree nodes.
	for index: int in range(tree_spots.size()):
		_add_tree(zone_root, definition, "DecoTree_%02d" % (index + 1), tree_spots[index], tree_species[index], rng, false)
	zone_root.set_meta("decorative_tree_count", tree_spots.size())
	# 3. Edge saplings feather the canopy into the surrounding meadow.
	var saplings_placed: int = 0
	for _index: int in range(int(plan.sapling_count)):
		var spot: Vector2 = _find_sapling_spot(rng, center, radius, choppables, spawns, bounds, water_check, placed)
		if spot == Vector2(INF, INF):
			continue
		placed.append(spot)
		saplings_placed += 1
		_add_tree(zone_root, definition, "Sapling_%02d" % saplings_placed, spot, plan.sapling_species as StringName, rng, true)
	zone_root.set_meta("sapling_count", saplings_placed)
	# 4. Undergrowth: fallen logs, ferns, bushes, mushrooms, rocks, wildflowers.
	var piece_positions: Array[Vector2] = []
	var counter: int = 0
	for _index: int in range(int(plan.logs)):
		counter += _place_log(zone_root, definition, counter + 1, rng, center, radius, choppables, spawns, bounds, water_check, placed, piece_positions)
	# Ground-detail ferns/mushrooms/flowers are omitted (non-gameplay clutter);
	# logs, bushes and undergrowth rocks remain as readable silhouettes.
	var piece_plan: Array = [
		[&"bush", 0.72, 1.06, int(plan.bushes)],
		[&"rock", 0.66, 1.08, int(plan.rocks)],
	]
	for entry: Array in piece_plan:
		var kind: StringName = entry[0] as StringName
		for _index: int in range(int(entry[3])):
			var spot: Vector2 = _find_piece_spot(rng, center, radius, float(entry[1]), float(entry[2]), choppables, spawns, bounds, water_check, placed, piece_positions, 0.8, 0.95)
			if spot == Vector2(INF, INF):
				continue
			piece_positions.append(spot)
			counter += 1
			_add_undergrowth(zone_root, definition, "Undergrowth_%02d" % counter, spot, kind, rng)
	zone_root.set_meta("undergrowth_count", counter)
	return zone_root


static func _point_allowed(point: Vector2, choppables: Array[Vector2], spawns: Array[Vector2], bounds: Rect2, water_check: Callable, chop_clearance: float, spawn_clearance: float = SPAWN_CLEARANCE, inset: float = BOUNDS_INSET) -> bool:
	if not bounds.grow(-inset).has_point(point):
		return false
	for spawn: Vector2 in spawns:
		if point.distance_squared_to(spawn) < spawn_clearance * spawn_clearance:
			return false
	for chop: Vector2 in choppables:
		if point.distance_squared_to(chop) < chop_clearance * chop_clearance:
			return false
	if water_check.is_valid() and bool(water_check.call(point.x, point.y)):
		return false
	return true


static func _is_spaced(point: Vector2, placed: Array[Vector2], spacing: float) -> bool:
	var limit: float = spacing * spacing
	for other: Vector2 in placed:
		if point.distance_squared_to(other) < limit:
			return false
	return true


static func _tree_candidate(rng: RandomNumberGenerator, center: Vector2, place_radius: float) -> Vector2:
	var angle: float = rng.randf() * TAU
	var r: float
	if rng.randf() < 0.72:
		r = place_radius * pow(rng.randf(), 0.62)
	else:
		r = place_radius * rng.randf_range(0.68, 1.0)
	return center + Vector2(cos(angle), sin(angle)) * r


## Builds a centre-weighted candidate pool once per zone from a fine jittered
## grid, filtered by every hard exclusion (bounds inset, spawn clearings,
## choppables, water). A dense pool lets the passes below pack trees into the
## narrow pockets a forest zone has left once its choppable trunks are placed.
static func _collect_tree_pool(rng: RandomNumberGenerator, center: Vector2, radius: float, choppables: Array[Vector2], spawns: Array[Vector2], bounds: Rect2, water_check: Callable) -> Array[Vector2]:
	var place_radius: float = maxf(radius - EDGE_TREE_INSET, 0.25)
	var step: float = 0.16
	var keyed: Array = []
	var allowed_bounds: Rect2 = bounds.grow(-BOUNDS_INSET)
	var chop_grid: Dictionary = ForestPlacementGrid.build(choppables, CHOPPABLE_CLEARANCE)
	var chop_clear_sq: float = CHOPPABLE_CLEARANCE * CHOPPABLE_CLEARANCE
	var spawn_clear_sq: float = SPAWN_CLEARANCE * SPAWN_CLEARANCE
	var has_water_check: bool = water_check.is_valid()
	var grid_z: float = -place_radius
	while grid_z <= place_radius + 0.001:
		var grid_x: float = -place_radius
		while grid_x <= place_radius + 0.001:
			var offset := Vector2(grid_x, grid_z) + Vector2(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05))
			var jitter_weight: float = rng.randf_range(-0.22, 0.22)
			var offset_len: float = offset.length()
			if offset_len <= place_radius:
				var point: Vector2 = center + offset
				var allowed: bool = allowed_bounds.has_point(point)
				if allowed:
					for spawn: Vector2 in spawns:
						if point.distance_squared_to(spawn) < spawn_clear_sq:
							allowed = false
							break
				if allowed and not choppables.is_empty():
					var gx: int = int(floor(point.x / CHOPPABLE_CLEARANCE))
					var gz: int = int(floor(point.y / CHOPPABLE_CLEARANCE))
					var base_key: int = (gx + ForestPlacementGrid.KEY_BIAS) * ForestPlacementGrid.KEY_STRIDE + (gz + ForestPlacementGrid.KEY_BIAS)
					for dx: int in range(-1, 2):
						if not allowed:
							break
						var row_key: int = base_key + dx * ForestPlacementGrid.KEY_STRIDE
						for dz: int in range(-1, 2):
							var bucket: Variant = chop_grid.get(row_key + dz, null)
							if bucket == null:
								continue
							for chop: Vector2 in (bucket as Array[Vector2]):
								if point.distance_squared_to(chop) < chop_clear_sq:
									allowed = false
									break
							if not allowed:
								break
				if allowed and has_water_check and bool(water_check.call(point.x, point.y)):
					allowed = false
				if allowed:
					var normalized: float = offset_len / place_radius
					keyed.append([normalized * normalized + jitter_weight, point])
			grid_x += step
		grid_z += step
	keyed.sort_custom(func(first: Array, second: Array) -> bool: return float(first[0]) < float(second[0]))
	var pool: Array[Vector2] = []
	for entry: Array in keyed:
		pool.append(entry[1] as Vector2)
	return pool


## Greedily adds the candidate with the largest clearance from already chosen
## trees, packing tight zones up to [param target] without breaking [param spacing].
static func _farthest_fill(pool: Array[Vector2], chosen: Array[Vector2], spacing: float, target: int) -> void:
	var remaining: Array[Vector2] = []
	remaining.assign(pool)
	while chosen.size() < target:
		var best_index: int = -1
		var best_clearance: float = -1.0
		for index: int in range(remaining.size()):
			var candidate: Vector2 = remaining[index]
			if not _is_spaced(candidate, chosen, spacing):
				continue
			var nearest: float = INF
			for other: Vector2 in chosen:
				nearest = minf(nearest, candidate.distance_squared_to(other))
			if nearest > best_clearance:
				best_clearance = nearest
				best_index = index
		if best_index < 0:
			break
		chosen.append(remaining[best_index])
		remaining.remove_at(best_index)


static func _find_sapling_spot(rng: RandomNumberGenerator, center: Vector2, radius: float, choppables: Array[Vector2], spawns: Array[Vector2], bounds: Rect2, water_check: Callable, placed: Array[Vector2]) -> Vector2:
	var inner: float = radius * 0.72
	var outer: float = radius + 0.25
	for _attempt: int in range(MAX_PLACEMENT_ATTEMPTS):
		var angle: float = rng.randf() * TAU
		var point: Vector2 = center + Vector2(cos(angle), sin(angle)) * rng.randf_range(inner, outer)
		if not _is_spaced(point, placed, TREE_SPACING_MIN):
			continue
		if not _point_allowed(point, choppables, spawns, bounds, water_check, CHOPPABLE_CLEARANCE):
			continue
		return point
	return Vector2(INF, INF)


static func _floor_candidate(rng: RandomNumberGenerator, center: Vector2, radius: float, tree_positions: Array[Vector2]) -> Vector2:
	var anchor: Vector2 = center
	if not tree_positions.is_empty() and rng.randf() < 0.85:
		anchor = tree_positions[rng.randi_range(0, tree_positions.size() - 1)]
	var angle: float = rng.randf() * TAU
	var candidate: Vector2 = anchor + Vector2(cos(angle), sin(angle)) * rng.randf_range(0.0, 0.3) * radius
	var offset: Vector2 = candidate - center
	var max_r: float = maxf(radius - 0.45, 0.2)
	if offset.length() > max_r:
		candidate = center + offset.normalized() * max_r
	return candidate


static func _find_piece_spot(rng: RandomNumberGenerator, center: Vector2, radius: float, band_min: float, band_max: float, choppables: Array[Vector2], spawns: Array[Vector2], bounds: Rect2, water_check: Callable, trees: Array[Vector2], occupied: Array[Vector2], trunk_clearance: float, piece_spacing: float) -> Vector2:
	for _attempt: int in range(240):
		var angle: float = rng.randf() * TAU
		var point: Vector2 = center + Vector2(cos(angle), sin(angle)) * rng.randf_range(band_min * radius, band_max * radius)
		if not _is_spaced(point, trees, trunk_clearance):
			continue
		if not _is_spaced(point, occupied, piece_spacing):
			continue
		if not _point_allowed(point, choppables, spawns, bounds, water_check, 1.1, SPAWN_CLEARANCE, 0.9):
			continue
		return point
	return Vector2(INF, INF)


static func _material(kind: StringName) -> StandardMaterial3D:
	if _materials.has(kind):
		return _materials[kind] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.roughness = 1.0
	material.metallic = 0.0
	match kind:
		&"vertex":
			material.albedo_color = Color.WHITE
			material.vertex_color_use_as_albedo = true
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		&"floor":
			material.albedo_color = Color.WHITE
			material.vertex_color_use_as_albedo = true
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			material.render_priority = 1
		&"log_bark":
			material.albedo_color = LOG_BARK
		&"log_wood":
			material.albedo_color = LOG_WOOD
		&"moss":
			material.albedo_color = MOSS
	_materials[kind] = material
	return material


## Creates a `DecoTree_*` / `Sapling_*` root. Uses the shared placeholder species
## model when the content factory knows `resource.tree_<species>`, otherwise a
## merged vertex-coloured fallback mesh so forests render before models land.
static func _add_tree(zone_root: Node3D, definition: MapDefinition, node_name: String, spot: Vector2, species: StringName, rng: RandomNumberGenerator, sapling: bool) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	var ground_y: float = TerrainShape.height_at(definition, spot.x, spot.y)
	root.position = Vector3(spot.x, ground_y - 0.04, spot.y)
	root.rotation.y = rng.randf() * TAU
	root.set_meta("species", String(species))
	root.set_meta("world_xz", spot)
	root.set_meta("is_sapling", sapling)
	zone_root.add_child(root)
	var scale_factor: float = rng.randf_range(0.42, 0.56) if sapling else FoliageVariation.scale(rng)
	var model: Node3D = _try_placeholder_tree(species, scale_factor, sapling)
	if model != null:
		model.name = "Model"
		FoliageVariation.apply_model_tint(model, rng)
		root.add_child(model)
		StaticModelBatcher.merge_model(model, "forest|%s" % String(species))
		return root
	var mesh: ArrayMesh = _build_fallback_tree_mesh(species, rng.randi(), sapling)
	var instance := MeshInstance3D.new()
	instance.name = "Canopy"
	instance.mesh = mesh
	instance.material_override = FoliageVariation.tinted_material(_material(&"vertex"), rng)
	instance.scale = Vector3.ONE * scale_factor
	root.add_child(instance)
	return root


static func _try_placeholder_tree(species: StringName, scale_factor: float, sapling: bool) -> Node3D:
	var key: StringName = StringName(SPECIES_KEY_PREFIX + String(species))
	if not PlaceholderModelFactory.is_known_key(key):
		return null
	var model: Node3D = PlaceholderModelFactory.build_model(key)
	if model == null:
		return null
	if sapling:
		model.scale = Vector3(scale_factor * 0.86, scale_factor, scale_factor * 0.86)
	else:
		model.scale = Vector3.ONE * scale_factor
	return model


static func _place_log(zone_root: Node3D, definition: MapDefinition, serial: int, rng: RandomNumberGenerator, center: Vector2, radius: float, choppables: Array[Vector2], spawns: Array[Vector2], bounds: Rect2, water_check: Callable, trees: Array[Vector2], occupied: Array[Vector2]) -> int:
	for _attempt: int in range(240):
		var angle: float = rng.randf() * TAU
		var point: Vector2 = center + Vector2(cos(angle), sin(angle)) * rng.randf_range(0.42 * radius, 0.82 * radius)
		var yaw: float = rng.randf() * TAU
		var length: float = rng.randf_range(1.9, 2.5)
		var half: Vector2 = Vector2(cos(yaw), sin(yaw)) * (length * 0.5 + 0.25)
		if not _is_spaced(point, trees, 0.95) or not _is_spaced(point, occupied, 1.1):
			continue
		if not _point_allowed(point, choppables, spawns, bounds, water_check, 1.15, SPAWN_CLEARANCE, 0.9):
			continue
		if not _point_allowed(point - half, choppables, spawns, bounds, water_check, 1.05, SPAWN_CLEARANCE, 0.55):
			continue
		if not _point_allowed(point + half, choppables, spawns, bounds, water_check, 1.05, SPAWN_CLEARANCE, 0.55):
			continue
		_build_log(zone_root, definition, "Undergrowth_%02d" % serial, point, yaw, length, rng)
		occupied.append(point)
		return 1
	return 0


static func _build_log(zone_root: Node3D, definition: MapDefinition, node_name: String, spot: Vector2, yaw: float, length: float, rng: RandomNumberGenerator) -> void:
	var log_radius: float = rng.randf_range(0.19, 0.25)
	var log_node := Node3D.new()
	log_node.name = node_name
	log_node.position = Vector3(spot.x, TerrainShape.height_at(definition, spot.x, spot.y) + log_radius * 0.86 + 0.03, spot.y)
	log_node.rotation = Vector3(rng.randf_range(-0.04, 0.04), yaw, rng.randf_range(-0.05, 0.05))
	zone_root.add_child(log_node)
	var trunk := CylinderMesh.new()
	trunk.top_radius = log_radius * 0.88
	trunk.bottom_radius = log_radius
	trunk.height = length
	trunk.radial_segments = 7
	trunk.rings = 0
	ValleyDressing.mesh_instance(log_node, "Trunk", trunk, _material(&"log_bark"), Vector3.ZERO, Vector3.ONE, Vector3(0.0, 0.0, PI * 0.5))
	var cap := CylinderMesh.new()
	cap.top_radius = log_radius * 0.8
	cap.bottom_radius = log_radius * 0.8
	cap.height = 0.05
	cap.radial_segments = 7
	cap.rings = 0
	ValleyDressing.mesh_instance(log_node, "EndCapA", cap, _material(&"log_wood"), Vector3(-length * 0.5 - 0.02, 0.0, 0.0), Vector3.ONE, Vector3(0.0, 0.0, PI * 0.5))
	ValleyDressing.mesh_instance(log_node, "EndCapB", cap, _material(&"log_wood"), Vector3(length * 0.5 + 0.02, 0.0, 0.0), Vector3.ONE, Vector3(0.0, 0.0, PI * 0.5))
	ValleyDressing.mesh_instance(log_node, "MossPatch", ValleyDressing.icosa_mesh(log_radius * 1.45, 53 + rng.randi_range(0, 40)), _material(&"moss"), Vector3(rng.randf_range(-0.35, 0.35), log_radius * 0.72, 0.02), Vector3(1.3, 0.36, 0.9))
	var branch := CylinderMesh.new()
	branch.top_radius = 0.035
	branch.bottom_radius = 0.06
	branch.height = 0.5
	branch.radial_segments = 5
	branch.rings = 0
	ValleyDressing.mesh_instance(log_node, "StubBranch", branch, _material(&"log_bark"), Vector3(rng.randf_range(-0.5, 0.5), log_radius + 0.16, 0.05), Vector3.ONE, Vector3(0.25, 0.3, -0.6))


static func _shade(color: Color, factor: float) -> Color:
	return Color(clampf(color.r * factor, 0.0, 1.0), clampf(color.g * factor, 0.0, 1.0), clampf(color.b * factor, 0.0, 1.0), 1.0)


static func _tint(color: Color, factor: float, warmth: float = 0.0) -> Color:
	return Color(
		clampf(color.r * factor * (1.0 + warmth), 0.0, 1.0),
		clampf(color.g * factor, 0.0, 1.0),
		clampf(color.b * factor * (1.0 - warmth), 0.0, 1.0),
		1.0
	)


## Adds a flat-shaded triangle whose normal always faces away from
## [param outward_from]. Colours are authored in sRGB and stored linear.
static func _face(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, outward_from: Vector3) -> void:
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.length_squared() < 0.0000001:
		return
	normal = normal.normalized()
	if normal.dot((a + b + c) / 3.0 - outward_from) < 0.0:
		var swap_p: Vector3 = b
		b = c
		c = swap_p
		var swap_c: Color = cb
		cb = cc
		cc = swap_c
		normal = -normal
	for pair: Array in [[a, ca], [b, cb], [c, cc]]:
		surface.set_normal(normal)
		surface.set_color((pair[1] as Color).srgb_to_linear())
		surface.add_vertex(pair[0] as Vector3)


static func _add_trunk(surface: SurfaceTool, base: Vector3, height: float, bottom_radius: float, top_radius: float, segments: int, col_bottom: Color, col_top: Color, lean: Vector3, birch: bool = false) -> void:
	var levels: int = 4 if birch else 2
	for level: int in range(levels):
		var t0: float = float(level) / float(levels)
		var t1: float = float(level + 1) / float(levels)
		var c0: Color = col_bottom.lerp(col_top, t0)
		var c1: Color = col_bottom.lerp(col_top, t1)
		if birch and level % 2 == 1:
			c0 = c0.lerp(BIRCH_FLECK, 0.6)
			c1 = c1.lerp(BIRCH_FLECK, 0.18)
		var r0: float = lerpf(bottom_radius, top_radius, t0)
		var r1: float = lerpf(bottom_radius, top_radius, t1)
		var p0: Vector3 = base + Vector3(0.0, height * t0, 0.0) + lean * t0
		var p1: Vector3 = base + Vector3(0.0, height * t1, 0.0) + lean * t1
		var axis_ref: Vector3 = Vector3(p0.x, 0.0, p0.z)
		for seg: int in range(segments):
			var a0: float = TAU * float(seg) / float(segments)
			var a1: float = TAU * float(seg + 1) / float(segments)
			var b0: Vector3 = p0 + Vector3(cos(a0), 0.0, sin(a0)) * r0
			var b1: Vector3 = p0 + Vector3(cos(a1), 0.0, sin(a1)) * r0
			var u0: Vector3 = p1 + Vector3(cos(a0), 0.0, sin(a0)) * r1
			var u1: Vector3 = p1 + Vector3(cos(a1), 0.0, sin(a1)) * r1
			var shade: float = 0.9 + 0.12 * sin(float(seg) * 1.3 + float(level))
			_face(surface, b0, b1, u1, _shade(c0, shade), _shade(c0, shade), _shade(c1, shade), axis_ref)
			_face(surface, b0, u1, u0, _shade(c0, shade), _shade(c1, shade), _shade(c1, shade), axis_ref)


static func _add_cone(surface: SurfaceTool, axis: Vector3, radius: float, height: float, segments: int, yaw: float, col_rim: Color, col_tip: Color, seed_i: int = 0) -> void:
	var apex: Vector3 = axis + Vector3(0.0, height, 0.0)
	var rim: Array[Vector3] = []
	for i: int in range(segments):
		var angle: float = TAU * float(i) / float(segments) + yaw
		var jitter: float = 0.92 + 0.12 * sin(float(i) * 2.1 + float(seed_i))
		rim.append(axis + Vector3(cos(angle) * radius * jitter, 0.0, sin(angle) * radius * jitter))
	var under_ref: Vector3 = axis + Vector3(0.0, 10.0, 0.0)
	var col_under: Color = col_rim.darkened(0.4)
	for i: int in range(segments):
		var b0: Vector3 = rim[i]
		var b1: Vector3 = rim[(i + 1) % segments]
		var shade: float = 0.88 + 0.14 * sin(float(i) * 1.7 + float(seed_i) * 0.7)
		var c_lo: Color = _shade(col_rim, shade)
		_face(surface, b0, b1, apex, c_lo, c_lo, _shade(col_tip, shade), axis)
		_face(surface, b0, b1, axis + Vector3(0.0, 0.02, 0.0), col_under, col_under, col_under.darkened(0.12), under_ref)


static func _add_blob(surface: SurfaceTool, center: Vector3, radius: float, squash: Vector3, seed_i: int, col_bottom: Color, col_mid: Color, col_top: Color, jitter: float = 0.14) -> void:
	var verts: Array[Vector3] = []
	for raw: Vector3 in _ICO_RAW:
		var n: Vector3 = raw.normalized()
		var k: float = 1.0 + jitter * sin(n.x * 12.7 + n.y * 7.3 + n.z * 9.1 + float(seed_i) * 1.37)
		verts.append(center + Vector3(n.x * k * radius * squash.x, n.y * k * radius * squash.y, n.z * k * radius * squash.z))
	for face_index: int in range(_ICO_FACES.size()):
		var face: Array = _ICO_FACES[face_index]
		var a: Vector3 = verts[int(face[0])]
		var b: Vector3 = verts[int(face[1])]
		var c: Vector3 = verts[int(face[2])]
		var up: float = ((a + b + c) / 3.0 - center).normalized().y
		var t: float = clampf(up * 0.5 + 0.5 + 0.1 * sin(float(seed_i + face_index * 7) * 2.3), 0.0, 1.0)
		var col: Color = col_bottom.lerp(col_mid, clampf(t * 2.0, 0.0, 1.0))
		col = col.lerp(col_top, clampf((t - 0.5) * 2.0, 0.0, 1.0))
		col = _shade(col, 0.93 + 0.1 * absf(sin(float(seed_i * 3 + face_index) * 1.9)))
		_face(surface, a, b, c, col, col, col, center)


## Builds the procedural fallback tree for [param species] as one merged,
## vertex-coloured mesh (single draw call). Native heights are roughly
## pine 5.8 m, oak 5.3 m, birch 5.5 m, maple 5.0 m before world scale.
static func _build_fallback_tree_mesh(species: StringName, variant_seed: int, sapling: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(variant_seed) * 2654435 + 977
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slim: float = 0.78 if sapling else 1.0
	var tint: float = rng.randf_range(0.93, 1.05)
	var warmth: float = rng.randf_range(-0.03, 0.05)
	match species:
		&"oak":
			_mesh_oak(surface, rng, slim, tint, warmth)
		&"birch":
			_mesh_birch(surface, rng, slim, tint, warmth)
		&"maple":
			_mesh_maple(surface, rng, slim, tint, warmth)
		_:
			_mesh_pine(surface, rng, slim, tint, warmth)
	return surface.commit()


static func _mesh_pine(surface: SurfaceTool, rng: RandomNumberGenerator, slim: float, tint: float, warmth: float) -> void:
	var trunk_h: float = rng.randf_range(1.45, 1.85)
	var lean := Vector3(rng.randf_range(-0.06, 0.06), 0.0, rng.randf_range(-0.06, 0.06))
	_add_trunk(surface, Vector3.ZERO, trunk_h + 0.5, 0.3 * slim, 0.13 * slim, 7, _tint(BARK_DARK, tint), _tint(BARK_MID, tint), lean)
	var tiers: Array = [
		[1.5, 1.75, 1.05, PINE_DEEP],
		[1.3, 1.65, 2.0, PINE_MID],
		[1.08, 1.5, 2.9, PINE_MID],
		[0.82, 1.36, 3.76, PINE_LIGHT],
		[0.52, 1.2, 4.56, PINE_LIGHT],
	]
	for index: int in range(tiers.size()):
		var tier: Array = tiers[index]
		var axis := Vector3(rng.randf_range(-0.08, 0.08), float(tier[2]), rng.randf_range(-0.08, 0.08))
		var base_col: Color = tier[3] as Color
		var rim_col: Color = _tint(base_col.darkened(0.08), tint, warmth)
		var tip_col: Color = _tint(base_col.lightened(0.22), tint, warmth)
		_add_cone(surface, axis, float(tier[0]) * slim, float(tier[1]), 8, rng.randf() * TAU, rim_col, tip_col, rng.randi_range(0, 99))


static func _mesh_oak(surface: SurfaceTool, rng: RandomNumberGenerator, slim: float, tint: float, warmth: float) -> void:
	var lean := Vector3(rng.randf_range(-0.05, 0.05), 0.0, rng.randf_range(-0.05, 0.05))
	_add_trunk(surface, Vector3.ZERO, 2.45, 0.46 * slim, 0.25 * slim, 7, _tint(BARK_DARK, tint), _tint(BARK_MID, tint), lean)
	var cx: float = rng.randf_range(-0.1, 0.1)
	var cz: float = rng.randf_range(-0.1, 0.1)
	var blobs: Array = [
		[Vector3(cx, 3.46, cz), 1.38, Vector3(1.0, 0.86, 1.0)],
		[Vector3(cx + 0.98, 3.02, cz + 0.4), 0.94, Vector3(1.0, 0.85, 1.0)],
		[Vector3(cx - 0.92, 2.98, cz - 0.38), 0.96, Vector3(1.0, 0.88, 1.0)],
		[Vector3(cx + 0.2, 3.04, cz - 0.9), 0.88, Vector3(1.0, 0.84, 1.0)],
		[Vector3(cx - 0.24, 3.1, cz + 0.88), 0.86, Vector3(1.0, 0.86, 1.0)],
		[Vector3(cx + 0.14, 4.34, cz - 0.08), 0.98, Vector3(1.0, 0.92, 1.0)],
	]
	var top_jitter: float = rng.randf_range(-0.04, 0.06)
	for index: int in range(blobs.size()):
		var blob: Array = blobs[index]
		var pos: Vector3 = blob[0] as Vector3
		pos += Vector3(rng.randf_range(-0.14, 0.14), rng.randf_range(-0.12, 0.12), rng.randf_range(-0.14, 0.14))
		_add_blob(
			surface, pos, float(blob[1]) * slim, blob[2] as Vector3, rng.randi_range(0, 999),
			_tint(OAK_DARK, tint, warmth), _tint(OAK_MID, tint, warmth), _tint(OAK_LIGHT, tint + top_jitter, warmth)
		)


static func _mesh_birch(surface: SurfaceTool, rng: RandomNumberGenerator, slim: float, tint: float, warmth: float) -> void:
	var trunk_h: float = rng.randf_range(3.0, 3.4)
	var lean := Vector3(rng.randf_range(-0.12, 0.12), 0.0, rng.randf_range(-0.12, 0.12))
	var birch_white: Color = _tint(BIRCH_BARK, tint)
	_add_trunk(surface, Vector3.ZERO, trunk_h, 0.18 * slim, 0.08 * slim, 7, birch_white, _tint(BIRCH_BARK.darkened(0.06), tint), lean, true)
	var top := Vector3(lean.x, trunk_h, lean.z)
	_add_trunk(surface, top, 1.75, 0.075 * slim, 0.035 * slim, 6, birch_white, _tint(BIRCH_BARK.darkened(0.04), tint), Vector3(lean.x * 0.45, 0.0, lean.z * 0.45), true)
	var blobs: Array = [
		[top + Vector3(0.0, 0.5, 0.0), 1.14, Vector3(1.0, 1.08, 1.0)],
		[top + Vector3(0.66, 0.02, 0.3), 0.84, Vector3(1.0, 1.02, 1.0)],
		[top + Vector3(-0.6, 0.3, -0.26), 0.88, Vector3(1.0, 1.04, 1.0)],
		[top + Vector3(0.08, 1.5, -0.1), 0.8, Vector3(1.0, 1.1, 1.0)],
	]
	for index: int in range(blobs.size()):
		var blob: Array = blobs[index]
		var pos: Vector3 = (blob[0] as Vector3) + Vector3(rng.randf_range(-0.1, 0.1), rng.randf_range(-0.08, 0.1), rng.randf_range(-0.1, 0.1))
		_add_blob(
			surface, pos, float(blob[1]) * slim, blob[2] as Vector3, rng.randi_range(0, 999),
			_tint(BIRCH_DARK, tint, warmth), _tint(BIRCH_MID, tint, warmth), _tint(BIRCH_LIGHT, tint, warmth)
		)


static func _mesh_maple(surface: SurfaceTool, rng: RandomNumberGenerator, slim: float, tint: float, warmth: float) -> void:
	var lean := Vector3(rng.randf_range(-0.05, 0.05), 0.0, rng.randf_range(-0.05, 0.05))
	_add_trunk(surface, Vector3.ZERO, 2.2, 0.36 * slim, 0.2 * slim, 7, _tint(BARK_DARK, tint), _tint(BARK_LIGHT, tint), lean)
	var cx: float = rng.randf_range(-0.08, 0.08)
	var cz: float = rng.randf_range(-0.08, 0.08)
	var blobs: Array = [
		[Vector3(cx, 3.3, cz), 1.34, Vector3(1.0, 0.9, 1.0)],
		[Vector3(cx + 0.88, 2.92, cz + 0.34), 0.96, Vector3(1.0, 0.88, 1.0)],
		[Vector3(cx - 0.84, 2.96, cz - 0.28), 0.98, Vector3(1.0, 0.9, 1.0)],
		[Vector3(cx + 0.08, 3.02, cz - 0.86), 0.9, Vector3(1.0, 0.86, 1.0)],
		[Vector3(cx - 0.06, 4.06, cz + 0.08), 0.96, Vector3(1.0, 0.94, 1.0)],
	]
	for index: int in range(blobs.size()):
		var blob: Array = blobs[index]
		var pos: Vector3 = (blob[0] as Vector3) + Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.1, 0.1), rng.randf_range(-0.12, 0.12))
		var top_col: Color = MAPLE_GOLD if rng.randf() < 0.45 else MAPLE_LIGHT
		_add_blob(
			surface, pos, float(blob[1]) * slim, blob[2] as Vector3, rng.randi_range(0, 999),
			_tint(MAPLE_DARK, tint, warmth), _tint(MAPLE_MID, tint, warmth), _tint(top_col, tint, warmth)
		)


static func _with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, alpha)


## Soft irregular mossy/earth patch that drapes over the terrain. Vertex alpha
## fades to zero at the rim so the patch sinks into the meadow without a hard edge.
static func _add_floor_patch(zone_root: Node3D, definition: MapDefinition, node_name: String, center: Vector2, radius: float, rng: RandomNumberGenerator) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var is_moss: bool = rng.randf() < 0.66
	var palette: Array[Color] = FLOOR_MOSS if is_moss else FLOOR_EARTH
	var base_col: Color = palette[rng.randi_range(0, palette.size() - 1)].lerp(palette[rng.randi_range(0, palette.size() - 1)], rng.randf_range(0.2, 0.8))
	var segments: int = 12
	var phase: float = rng.randf() * TAU
	var rot: float = rng.randf() * TAU
	var outer: Array[Vector3] = []
	var mid: Array[Vector3] = []
	for i: int in range(segments):
		var angle: float = rot + TAU * float(i) / float(segments)
		var lobe: float = clampf(0.8 + 0.2 * sin(float(i) * 2.3 + phase) + 0.12 * sin(float(i) * 4.7 + phase * 1.7), 0.64, 1.14)
		var dir := Vector2(cos(angle), sin(angle))
		var p_out: Vector2 = center + dir * radius * lobe
		var p_mid: Vector2 = center + dir * radius * 0.56 * lobe
		outer.append(Vector3(p_out.x, TerrainShape.height_at(definition, p_out.x, p_out.y) + FLOOR_OFFSET, p_out.y))
		mid.append(Vector3(p_mid.x, TerrainShape.height_at(definition, p_mid.x, p_mid.y) + FLOOR_OFFSET + 0.012, p_mid.y))
	var center_pos := Vector3(center.x, TerrainShape.height_at(definition, center.x, center.y) + FLOOR_OFFSET + 0.02, center.y)
	var c_col: Color = _with_alpha(base_col.lightened(0.06), 0.62)
	var m_col: Color = _with_alpha(base_col, 0.5)
	var o_col: Color = _with_alpha(base_col.darkened(0.06), 0.0)
	var up_ref: Vector3 = center_pos - Vector3(0.0, 10.0, 0.0)
	for i: int in range(segments):
		var j: int = (i + 1) % segments
		_face(surface, center_pos, mid[i], mid[j], c_col, m_col, m_col, up_ref)
		_face(surface, mid[i], outer[i], outer[j], m_col, o_col, o_col, up_ref)
		_face(surface, mid[i], outer[j], mid[j], m_col, o_col, m_col, up_ref)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = surface.commit()
	instance.material_override = _material(&"floor")
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone_root.add_child(instance)


static func _add_undergrowth(zone_root: Node3D, definition: MapDefinition, node_name: String, spot: Vector2, kind: StringName, rng: RandomNumberGenerator) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		&"fern":
			_mesh_fern(surface, rng)
		&"bush":
			_mesh_bush(surface, rng)
		&"mushroom":
			_mesh_mushrooms(surface, rng)
		&"rock":
			_mesh_rocks(surface, rng)
		_:
			_mesh_wildflowers(surface, rng)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = surface.commit()
	instance.material_override = FoliageVariation.tinted_material(_material(&"vertex"), rng)
	instance.position = Vector3(spot.x, TerrainShape.height_at(definition, spot.x, spot.y) - 0.01, spot.y)
	instance.rotation.y = rng.randf() * TAU
	instance.scale = Vector3.ONE * FoliageVariation.scale(rng)
	zone_root.add_child(instance)


static func _mesh_fern(surface: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var fronds: int = rng.randi_range(7, 9)
	var up_ref := Vector3(0.0, -4.0, 0.0)
	for frond: int in range(fronds):
		var angle: float = TAU * float(frond) / float(fronds) + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var length: float = rng.randf_range(0.62, 0.95)
		var rise: float = rng.randf_range(0.42, 0.7)
		var width: float = rng.randf_range(0.11, 0.15)
		var steps: int = 4
		for step: int in range(steps):
			var t0: float = float(step) / float(steps)
			var t1: float = float(step + 1) / float(steps)
			var p0: Vector3 = dir * length * t0 + Vector3(0.0, rise * sin(t0 * PI * 0.62) + 0.04, 0.0)
			var p1: Vector3 = dir * length * t1 + Vector3(0.0, rise * sin(t1 * PI * 0.62) + 0.04, 0.0)
			var w0: float = width * (1.0 - t0 * 0.82)
			var w1: float = width * (1.0 - t1 * 0.86)
			var c0: Color = FERN_DARK.lerp(FERN_LIGHT, t0)
			var c1: Color = FERN_DARK.lerp(FERN_LIGHT, t1)
			_face(surface, p0 - side * w0, p0 + side * w0, p1 + side * w1, c0, c0, c1, up_ref)
			_face(surface, p0 - side * w0, p1 + side * w1, p1 - side * w1, c0, c1, c1, up_ref)


static func _mesh_bush(surface: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var count: int = rng.randi_range(3, 4)
	for index: int in range(count):
		var angle: float = TAU * float(index) / float(count) + rng.randf_range(-0.3, 0.3)
		var dist: float = 0.0 if index == 0 else rng.randf_range(0.32, 0.5)
		var radius: float = rng.randf_range(0.5, 0.66) if index == 0 else rng.randf_range(0.34, 0.48)
		var center := Vector3(cos(angle) * dist, radius * 0.62 + rng.randf_range(-0.02, 0.06), sin(angle) * dist)
		_add_blob(surface, center, radius, Vector3(1.0, 0.82, 1.0), rng.randi_range(0, 999), BUSH_DARK, BUSH_MID, BUSH_LIGHT)


static func _mesh_mushrooms(surface: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var count: int = rng.randi_range(2, 3)
	var red: bool = rng.randf() < 0.55
	for _index: int in range(count):
		var angle: float = rng.randf() * TAU
		var dist: float = rng.randf_range(0.08, 0.22)
		var base := Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		var stem_h: float = rng.randf_range(0.14, 0.26)
		var stem_r: float = rng.randf_range(0.028, 0.042)
		_add_trunk(surface, base, stem_h, stem_r, stem_r * 0.7, 5, STEM_COLOR.darkened(0.14), STEM_COLOR, Vector3.ZERO)
		var cap_r: float = rng.randf_range(0.11, 0.17)
		var cap_col: Color = MUSHROOM_RED if red else MUSHROOM_TAN
		var cap_center: Vector3 = base + Vector3(0.0, stem_h + cap_r * 0.08, 0.0)
		_add_blob(surface, cap_center, cap_r, Vector3(1.0, 0.55, 1.0), rng.randi_range(0, 999), cap_col.darkened(0.2), cap_col, cap_col.lightened(0.22))


static func _mesh_rocks(surface: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var big_r: float = rng.randf_range(0.36, 0.5)
	_add_blob(surface, Vector3(0.0, big_r * 0.52, 0.0), big_r, Vector3(1.1, 0.78, 0.95), rng.randi_range(0, 999), ROCK_DARK, ROCK_WARM, ROCK_LIGHT, 0.2)
	var side_angle: float = rng.randf() * TAU
	var small_r: float = big_r * rng.randf_range(0.45, 0.62)
	var side_pos := Vector3(cos(side_angle), 0.0, sin(side_angle)) * (big_r * 1.05) + Vector3(0.0, small_r * 0.5, 0.0)
	_add_blob(surface, side_pos, small_r, Vector3(1.0, 0.8, 1.0), rng.randi_range(0, 999), ROCK_DARK, ROCK_LIGHT, ROCK_LIGHT.lightened(0.1), 0.2)
	_add_blob(surface, Vector3(-0.04, big_r * 0.9, 0.02), big_r * 0.72, Vector3(1.0, 0.34, 0.95), rng.randi_range(0, 999), MOSS_DARK, MOSS, MOSS.lightened(0.1), 0.18)


static func _mesh_wildflowers(surface: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var count: int = rng.randi_range(5, 7)
	var up_ref := Vector3(0.0, -4.0, 0.0)
	var bloom_col: Color = FLOWER_COLORS[rng.randi_range(0, FLOWER_COLORS.size() - 1)]
	for _index: int in range(count):
		var angle: float = rng.randf() * TAU
		var dist: float = rng.randf_range(0.0, 0.34)
		var base := Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		var height: float = rng.randf_range(0.2, 0.36)
		var tip: Vector3 = base + Vector3(rng.randf_range(-0.05, 0.05), height, rng.randf_range(-0.05, 0.05))
		for cross: int in range(2):
			var side := Vector3(0.022, 0.0, 0.0) if cross == 0 else Vector3(0.0, 0.0, 0.022)
			var stem_dark: Color = FERN_DARK.darkened(0.1)
			_face(surface, base - side, base + side, tip, stem_dark, stem_dark, FERN_LIGHT, up_ref)
		var head_col: Color = bloom_col if rng.randf() < 0.8 else FLOWER_COLORS[rng.randi_range(0, FLOWER_COLORS.size() - 1)]
		_add_blob(
			surface, tip + Vector3(0.0, 0.03, 0.0), rng.randf_range(0.06, 0.085), Vector3(1.15, 0.72, 1.15),
			rng.randi_range(0, 999), head_col.darkened(0.18), head_col, head_col.lightened(0.15), 0.08
		)
