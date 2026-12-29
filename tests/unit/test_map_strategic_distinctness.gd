extends "res://tests/framework/test_case.gd"
## Distinctiveness guardrails: every concrete map owns a recognisable topology
## identity (central S-river, pond ring, diagonal ridge chain, perimeter mesa
## ring, bayou pools, twin lakes, ocean island styles, dense forest variants)
## and no two concrete maps are near-copies of each other.

const GEN = preload("res://scripts/domain/maps/map_generator.gd")
const MIN_PAIR_DISTANCE: float = 0.06
const WEIGHTS: Array[float] = [
	4.0, 4.0, 4.0, 4.0,
	4.0, 12.0, 2.0, 4.0, 1.0, 4.0, 6.0, 2.0,
	3.0, 4.0, 6.0, 2.0, 3.0, 3.0, 4.0,
	5.0, 5.0, 5.0, 2.0,
]


func test_riverlands_central_s_river_opposite_banks_and_fords() -> void:
	var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(&"riverlands")
	assert_not_null(config, "riverlands config loads")
	if config == null:
		return
	assert_eq(config.base_strategy, &"riverlands", "riverlands strategy")
	assert_eq(config.river_strategy, &"central_crossing", "riverlands uses central crossing")
	assert_eq(config.river_fords, 4, "riverlands places four fords")
	var preview: Dictionary = MapTypeCatalog.get_preview(&"riverlands")
	_assert_preview_river_central(preview, "riverlands preview")
	assert_true(_preview_features_contain(preview, "central"), "riverlands preview advertises central river")
	for size_id: StringName in MapSizePreset.all_ids():
		var players: int = MapSizePreset.get_capacity(size_id)
		var definition: MapDefinition = GEN.generate_for_match(44, size_id, players, null, &"riverlands")
		assert_not_null(definition, "riverlands %s generates" % String(size_id))
		if definition == null:
			continue
		_assert_valid(definition, "riverlands %s" % String(size_id))
		assert_true(definition.has_river(), "riverlands %s has river" % String(size_id))
		assert_true(definition.river_points.size() >= 5, "riverlands %s has curved river points" % String(size_id))
		var bounds: Rect2 = definition.playable_bounds
		var center: Vector2 = bounds.position + bounds.size * 0.5
		var min_dim: float = minf(bounds.size.x, bounds.size.y)
		var center_dist: float = TerrainShape.river_distance(definition, center.x, center.y)
		assert_true(center_dist <= min_dim * 0.12, "riverlands %s river crosses center (%.1f m away)" % [String(size_id), center_dist])
		var first: Vector2 = definition.river_points[0]
		var last: Vector2 = definition.river_points[definition.river_points.size() - 1]
		assert_true(_edge_distance(bounds, first) <= MapGenerator.RIVER_EDGE_INSET + 0.15, "riverlands %s river starts at edge" % String(size_id))
		assert_true(_edge_distance(bounds, last) <= MapGenerator.RIVER_EDGE_INSET + 0.15, "riverlands %s river ends at edge" % String(size_id))
		assert_eq(definition.ford_points.size(), 4, "riverlands %s keeps four central fords" % String(size_id))
		for ford: Vector2 in definition.ford_points:
			assert_true(TerrainShape.is_ford(definition, ford.x, ford.y), "riverlands %s ford is walkable" % String(size_id))
			assert_true(ford.distance_to(center) <= min_dim * 0.28, "riverlands %s ford is central" % String(size_id))
		var count: int = definition.spawn_points.size()
		if count >= 2:
			var axis: Vector2 = _river_bank_axis(definition)
			var left: int = 0
			var right: int = 0
			for spawn: Vector2 in definition.spawn_points:
				var side: float = axis.cross(spawn - center)
				if side >= 0.0:
					left += 1
				else:
					right += 1
			assert_true(left > 0 and right > 0, "riverlands %s puts spawns on both banks (%d/%d)" % [String(size_id), left, right])
			if count == 2:
				assert_eq(left, 1, "riverlands 2-player spawns on opposite banks")
		if size_id == MapSizePreset.ID_DUEL:
			var repeat: MapDefinition = GEN.generate_for_match(44, size_id, players, null, &"riverlands")
			assert_eq(_layout_signature(definition), _layout_signature(repeat), "riverlands duel deterministic")


func test_ponds_ring_highlands_diagonal_chain_and_badlands_mesa_ring() -> void:
	var ponds_def: MapDefinition = GEN.generate_for_match(42, &"duel", 2, null, &"ponds")
	_assert_valid(ponds_def, "ponds duel")
	if ponds_def != null:
		assert_false(ponds_def.has_river(), "ponds has no river")
		assert_false(ponds_def.water_radius > 0.0, "ponds has no central lake")
		assert_eq(ponds_def.extra_water_centers.size(), 4, "ponds places four ring ponds")
		var center: Vector2 = ponds_def.playable_bounds.position + ponds_def.playable_bounds.size * 0.5
		var min_r: float = INF
		var max_r: float = 0.0
		for pond: Vector2 in ponds_def.extra_water_centers:
			var d: float = pond.distance_to(center)
			min_r = minf(min_r, d)
			max_r = maxf(max_r, d)
		assert_true(max_r - min_r <= 12.0, "ponds ring radii stay concentric (%.1f..%.1f)" % [min_r, max_r])
	var highlands_def: MapDefinition = GEN.generate_for_match(42, &"duel", 2, null, &"highlands")
	_assert_valid(highlands_def, "highlands duel")
	if highlands_def != null:
		assert_false(highlands_def.has_river(), "highlands has no full river")
		assert_eq(highlands_def.ridge_centers.size(), 4, "highlands places two ridge pairs")
		assert_eq(highlands_def.pass_points.size(), 2, "highlands exposes two pass chokepoints")
		assert_true(_ridge_chain_is_diagonal(highlands_def), "highlands ridge centers form a diagonal chain")
		assert_true(highlands_def.hill_centers.size() >= 4, "highlands has flanking hills")
	var badlands_def: MapDefinition = GEN.generate_for_match(42, &"duel", 2, null, &"badlands")
	_assert_valid(badlands_def, "badlands duel")
	if badlands_def != null:
		assert_false(badlands_def.has_river(), "badlands has no river")
		assert_eq(badlands_def.biome, &"desert", "badlands is desert")
		assert_true(badlands_def.mountain_centers.size() >= 4, "badlands has a perimeter mesa ring")
		var center: Vector2 = badlands_def.playable_bounds.position + badlands_def.playable_bounds.size * 0.5
		var min_dim: float = minf(badlands_def.playable_bounds.size.x, badlands_def.playable_bounds.size.y)
		var far_mesas: int = 0
		for index: int in range(badlands_def.mountain_centers.size()):
			var distance: float = badlands_def.mountain_centers[index].distance_to(center)
			if distance >= min_dim * 0.38:
				far_mesas += 1
		assert_true(far_mesas >= 4, "badlands mesas hug the perimeter (%d far mesas)" % far_mesas)


func test_concrete_maps_have_unique_strategic_identities_and_pairwise_distance() -> void:
	var concrete: Array[StringName] = MapArchetypeRegistry.get_concrete_ids()
	assert_eq(concrete.size(), 13, "13 concrete maps compared")
	for size_id: StringName in [MapSizePreset.ID_DUEL, MapSizePreset.ID_FOUR]:
		var players: int = 2 if size_id == MapSizePreset.ID_DUEL else 4
		var defs: Dictionary = {}
		var vectors: Dictionary = {}
		var signatures: Dictionary = {}
		for id: StringName in concrete:
			var definition: MapDefinition = GEN.generate_for_match(42, size_id, players, null, id)
			assert_not_null(definition, "%s %s generates" % [String(id), String(size_id)])
			if definition == null:
				continue
			_assert_valid(definition, "%s %s" % [String(id), String(size_id)])
			defs[id] = definition
			vectors[id] = _feature_vector(definition)
			var identity: String = _identity_signature(definition)
			assert_false(signatures.has(identity), "%s duplicates identity of %s" % [String(id), String(signatures.get(identity, &""))])
			signatures[identity] = id
		assert_eq(signatures.size(), concrete.size(), "%s concrete identities are unique" % String(size_id))
		var min_distance: float = INF
		var closest_a: String = ""
		var closest_b: String = ""
		for i: int in range(concrete.size()):
			for j: int in range(i + 1, concrete.size()):
				var a: StringName = concrete[i]
				var b: StringName = concrete[j]
				if not vectors.has(a) or not vectors.has(b):
					continue
				var distance: float = _pair_distance(vectors[a] as Array[float], vectors[b] as Array[float])
				if distance < min_distance:
					min_distance = distance
					closest_a = String(a)
					closest_b = String(b)
				assert_true(distance >= MIN_PAIR_DISTANCE,
					"%s vs %s %s too similar (%.3f < %.2f)" % [String(a), String(b), String(size_id), distance, MIN_PAIR_DISTANCE])
		assert_true(min_distance >= MIN_PAIR_DISTANCE, "%s closest pair %s/%s is %.3f" % [String(size_id), closest_a, closest_b, min_distance])


func test_previews_match_topology_identity_and_modes_are_mystery() -> void:
	for id: StringName in MapArchetypeRegistry.get_concrete_ids():
		var preview: Dictionary = MapTypeCatalog.get_preview(id)
		var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(id)
		assert_not_null(config, "%s config" % String(id))
		if config == null:
			continue
		var model: Dictionary = MapPreviewModel.build_draw_model(preview)
		var diorama: Dictionary = MapPreview3DModel.build_diorama(preview)
		assert_eq(StringName(String(model.get("kind", &""))), id, "%s preview kind" % String(id))
		assert_eq(StringName(String(diorama.get("kind", &""))), id, "%s diorama kind" % String(id))
		assert_false(bool(model.get("mystery", false)), "%s concrete preview is not mystery" % String(id))
		assert_eq(StringName(String(diorama.get("biome", &""))), MapPreviewModel._resolve_biome(preview.get("biome", &"") as StringName, id), "%s diorama biome" % String(id))
		var preview_river: PackedVector2Array = model.get("river", PackedVector2Array()) as PackedVector2Array
		assert_eq(preview_river.size() >= 2, config.river_enabled, "%s preview river presence matches config" % String(id))
		if config.river_strategy == &"central_crossing" or config.river_strategy == &"winding_creek":
			_assert_preview_river_central(preview, "%s preview" % String(id))
		if not config.is_ocean() and config.pond_counts.size() > 0:
			var preview_water: Array = preview.get("water", []) as Array
			var expected_ponds: int = config.pond_count_for(MapSizePreset.ID_DUEL)
			if config.base_strategy != &"mainland":
				assert_eq(preview_water.size(), expected_ponds, "%s preview pond count matches config" % String(id))
		if config.pond_layout == &"ring":
			var water: Array = preview.get("water", []) as Array
			var radial_min: float = INF
			var radial_max: float = 0.0
			for entry: Variant in water:
				var pcenter: Vector2 = ((entry as Dictionary).get("center", Vector2.ZERO)) as Vector2
				radial_min = minf(radial_min, pcenter.length())
				radial_max = maxf(radial_max, pcenter.length())
			assert_true(radial_max - radial_min <= 0.12, "%s preview ponds form a ring" % String(id))
		if config.mountain_layout == &"perimeter_ring":
			var mountain_centers: PackedVector2Array = preview.get("mountain_centers", PackedVector2Array()) as PackedVector2Array
			assert_true(mountain_centers.size() >= 4, "%s preview shows perimeter mesas" % String(id))
			for center: Vector2 in mountain_centers:
				assert_true(center.length() >= 0.45, "%s preview mesa sits on perimeter" % String(id))
		if config.ridge_layout == &"diagonal_chain":
			var ridge_pts: PackedVector2Array = preview.get("mountain_centers", PackedVector2Array()) as PackedVector2Array
			assert_true(ridge_pts.size() >= 4 and _preview_chain_diagonal(ridge_pts), "%s preview shows diagonal mountain chain" % String(id))
			assert_true(_preview_features_contain(preview, "pass"), "%s preview advertises pass chokepoints" % String(id))
		if config.biome_id == &"forest":
			assert_true(bool(diorama.get("is_forest_map", false)), "%s diorama identifies forest map" % String(id))
	for mode_id: StringName in MapArchetypeRegistry.MODE_IDS:
		var preview: Dictionary = MapTypeCatalog.get_preview(mode_id)
		var model: Dictionary = MapPreviewModel.build_draw_model(preview)
		var diorama: Dictionary = MapPreview3DModel.build_diorama(preview)
		assert_true(bool(model.get("mystery", false)), "%s draw model uses mystery preview" % String(mode_id))
		assert_true(bool(diorama.get("mystery", false)), "%s diorama uses mystery preview" % String(mode_id))
		assert_eq(StringName(String(model.get("mystery_style", &""))), mode_id, "%s mystery style id" % String(mode_id))
		assert_true(bool(diorama.get("is_generator_mode", false)), "%s keeps generator-mode flag" % String(mode_id))


func _assert_valid(definition: MapDefinition, label: String) -> void:
	assert_not_null(definition, "%s definition exists" % label)
	if definition == null:
		return
	var errors: PackedStringArray = definition.validate()
	assert_eq(errors.size(), 0, "%s validates: %s" % [label, errors])
	var multi: PackedStringArray = MultiplayerMapValidator.validate(definition)
	assert_eq(multi.size(), 0, "%s multiplayer validates: %s" % [label, multi])


func _assert_preview_river_central(preview: Dictionary, label: String) -> void:
	var river: PackedVector2Array = preview.get("river", PackedVector2Array()) as PackedVector2Array
	assert_true(river.size() >= 2, "%s has river polyline" % label)
	if river.size() < 2:
		return
	var best: float = INF
	for index: int in range(river.size() - 1):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(Vector2.ZERO, river[index], river[index + 1])
		best = minf(best, closest.length())
	assert_true(best <= 0.12, "%s river crosses preview center (%.2f)" % [label, best])


func _preview_features_contain(preview: Dictionary, needle: String) -> bool:
	for feature: Variant in preview.get("features", []) as Array:
		if String(feature).to_lower().contains(needle):
			return true
	return false


func _preview_chain_diagonal(points: PackedVector2Array) -> bool:
	var sorted: Array[Vector2] = []
	for point: Vector2 in points:
		sorted.append(point)
	sorted.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var first: Vector2 = sorted[0]
	var last: Vector2 = sorted[sorted.size() - 1]
	var direction: Vector2 = last - first
	if direction.length_squared() < 0.01:
		return false
	var perpendicular: Vector2 = Vector2(-direction.y, direction.x).normalized()
	for point: Vector2 in sorted:
		if absf((point - first).dot(perpendicular)) > 0.22:
			return false
	return absf(direction.x) > 0.5 and absf(direction.y) > 0.5


func _ridge_chain_is_diagonal(definition: MapDefinition) -> bool:
	var points: PackedVector2Array = definition.ridge_centers
	if points.size() != 4:
		return false
	var center: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
	var direction: Vector2 = points[3] - points[0]
	if direction.length_squared() < 0.01:
		return false
	var perpendicular: Vector2 = Vector2(-direction.y, direction.x).normalized()
	for point: Vector2 in points:
		if absf((point - center).dot(perpendicular)) > 2.5:
			return false
	var angle: float = absf(atan2(absf(direction.y), absf(direction.x)))
	return angle >= deg_to_rad(20.0) and angle <= deg_to_rad(70.0)


func _river_bank_axis(definition: MapDefinition) -> Vector2:
	var center: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
	var best_index: int = 0
	var best_dist: float = INF
	for index: int in range(definition.river_points.size() - 1):
		var mid: Vector2 = definition.river_points[index].lerp(definition.river_points[index + 1], 0.5)
		var d: float = mid.distance_to(center)
		if d < best_dist:
			best_dist = d
			best_index = index
	var segment: Vector2 = definition.river_points[best_index + 1] - definition.river_points[best_index]
	return segment.normalized()


func _edge_distance(rect: Rect2, point: Vector2) -> float:
	return minf(
		minf(absf(point.x - rect.position.x), absf(point.x - rect.end.x)),
		minf(absf(point.y - rect.position.y), absf(point.y - rect.end.y))
	)


func _identity_signature(definition: MapDefinition) -> String:
	var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(definition.map_type_id)
	if config == null:
		return ""
	var center: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
	var water: String = "none"
	if definition.has_ocean():
		water = "ocean_shared" if _shared_main_island(definition) else "ocean_archipelago"
	elif definition.water_radius > 0.0:
		water = "lake_river"
	elif definition.has_river():
		var min_dim: float = minf(definition.playable_bounds.size.x, definition.playable_bounds.size.y)
		water = "central_river" if TerrainShape.river_distance(definition, center.x, center.y) < min_dim * 0.12 else "edge_river"
	elif definition.has_ponds():
		water = "ponds"
	return "%s|%s|%s|%s|%s|%.2f|%d|%d|%d|%.2f" % [
		String(definition.biome), water, String(config.pond_layout), str(config.opposite_ponds),
		String(config.ridge_layout) + "/" + String(config.mountain_layout), config.forest_density_multiplier,
		config.river_fords, config.ridge_pairs, config.hill_pair_bonus, config.resource_multiplier,
	]


func _shared_main_island(definition: MapDefinition) -> bool:
	if not definition.has_ocean():
		return false
	if definition.land_centers.size() <= 1:
		return true
	var min_r: float = INF
	var max_r: float = 0.0
	for radius: float in definition.land_radii:
		min_r = minf(min_r, radius)
		max_r = maxf(max_r, radius)
	return max_r >= min_r * 1.25


func _feature_vector(definition: MapDefinition) -> Array[float]:
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var min_dim: float = minf(bounds.size.x, bounds.size.y)
	var area: float = maxf(bounds.size.x * bounds.size.y, 1.0)
	var config: MapArchetypeConfig = MapArchetypeRegistry.get_config(definition.map_type_id)
	var biomes: Array[StringName] = [&"meadow", &"forest", &"desert", &"swamp"]
	var vector: Array[float] = []
	for biome: StringName in biomes:
		vector.append(1.0 if definition.biome == biome else 0.0)
	var has_river: bool = definition.has_river()
	var central: bool = has_river and TerrainShape.river_distance(definition, center.x, center.y) < min_dim * 0.12
	var edge: bool = has_river and not central
	var mean_pond_radius: float = 0.0
	if definition.extra_water_radii.size() > 0:
		var total: float = 0.0
		for radius: float in definition.extra_water_radii:
			total += radius
		mean_pond_radius = total / float(definition.extra_water_radii.size()) / 10.0
	var forest_area: float = 0.0
	for index: int in range(definition.forest_centers.size()):
		var r: float = definition.forest_radii[index] if index < definition.forest_radii.size() else 5.0
		forest_area += PI * r * r
	var players: int = maxi(definition.get_spawn_count(), 1)
	vector.append(1.0 if definition.has_ocean() else 0.0)
	vector.append(1.0 if _shared_main_island(definition) else 0.0)
	vector.append(float(definition.land_centers.size()) / 8.0)
	vector.append(1.0 if definition.water_radius > 0.0 else 0.0)
	vector.append(minf(definition.water_radius / 10.0, 1.0))
	vector.append(1.0 if has_river else 0.0)
	vector.append(1.0 if central else 0.0)
	vector.append(1.0 if edge else 0.0)
	vector.append(float(definition.extra_water_centers.size()) / 6.0)
	vector.append(mean_pond_radius)
	vector.append(1.0 if config != null and config.opposite_ponds and definition.extra_water_centers.size() >= 2 else 0.0)
	vector.append(float(definition.forest_centers.size()) / 20.0)
	vector.append(minf(forest_area / area, 1.0))
	vector.append(float(MapBiomeProfile.tree_budget(definition)) / (130.0 * float(players)))
	vector.append((config.forest_density_multiplier if config != null else 1.0) / 1.5)
	vector.append(float(definition.mountain_centers.size()) / 12.0)
	vector.append(float(definition.hill_centers.size()) / 16.0)
	vector.append(float(definition.ridge_centers.size()) / 4.0)
	vector.append((config.resource_multiplier if config != null else 1.0) / 2.0)
	return vector


func _pair_distance(a: Array[float], b: Array[float]) -> float:
	var total_weight: float = 0.0
	var sum: float = 0.0
	for index: int in range(mini(a.size(), b.size())):
		var weight: float = WEIGHTS[index] if index < WEIGHTS.size() else 1.0
		total_weight += weight
		sum += weight * absf(a[index] - b[index])
	return sum / maxf(total_weight, 0.001)


func _layout_signature(definition: MapDefinition) -> String:
	if definition == null:
		return ""
	return "%s|%s|%s|%s|%s" % [
		String(definition.map_type_id), str(definition.spawn_points), str(definition.river_points),
		str(definition.extra_water_centers), str(definition.forest_centers),
	]
