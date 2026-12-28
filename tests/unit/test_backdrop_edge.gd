extends "res://tests/framework/test_case.gd"
## Map-edge backdrop contract checks (ValleyBackdrop + ValleyGround remap):
## ring-0 seam tolerance, smooth hill rise into the horizon skirt, dense
## grounded tree belt, far layered peaks with snow caps, determinism, size
## presets (duel/four/huge) and per-biome gradient remap with meadow restore.

const MAP_PATH: String = "res://data/maps/test_valley.tres"
const SIZES: Array[StringName] = [&"duel", &"four", &"huge"]
const REMAP_BIOMES: Array[StringName] = [&"forest", &"desert", &"swamp"]
const GRADIENT_NODES: Array[String] = ["BackdropHills", "BackdropForestWall", "BackdropTreeLine", "BackdropPeaks"]


func _definition_for(size_id: StringName) -> MapDefinition:
	if size_id == MapSizePreset.ID_DUEL:
		var authored: MapDefinition = load(MAP_PATH) as MapDefinition
		if authored == null:
			return null
		return authored.duplicate(true) as MapDefinition
	if size_id == MapSizePreset.ID_FOUR:
		return MapGenerator.generate_for_match(4242, MapSizePreset.ID_FOUR, 4, null)
	if size_id == MapSizePreset.ID_HUGE:
		return MapGenerator.generate_for_match(777, MapSizePreset.ID_HUGE, 8, null)
	return MapGenerator.generate_for_match(31337, size_id, 0, null)


func _build_holder(definition: MapDefinition) -> Node3D:
	var holder := Node3D.new()
	holder.name = "BackdropTestHolder"
	ValleyBackdrop.build(definition, holder)
	return holder


func _arrays(node: MeshInstance3D) -> Array:
	return (node.mesh as ArrayMesh).surface_get_arrays(0)


func _border_offset(definition: MapDefinition, x: float, z: float) -> float:
	var theta: float = atan2(z, x)
	return Vector2(x, z).length() - ValleyBackdrop.border_distance(definition, theta)


func _outside_rect(definition: MapDefinition, x: float, z: float) -> float:
	var half: Vector2 = definition.ground_size * 0.5
	return maxf(absf(x) - half.x, absf(z) - half.y)


func _band_stats(
	definition: MapDefinition, vertices: PackedVector3Array, offsets: Array[float],
	stride: int, lo: float, hi: float
) -> Dictionary:
	var total: float = 0.0
	var count: int = 0
	var peak: float = -INF
	var smallest: float = INF
	for ring: int in range(offsets.size()):
		var offset: float = offsets[ring]
		if offset < lo or offset > hi:
			continue
		for i: int in range(stride):
			var theta: float = TAU * float(i) / float(stride)
			var relative: float = vertices[ring * stride + i].y - ValleyBackdrop.height_at_offset(definition, theta, 0.0)
			total += relative
			count += 1
			peak = maxf(peak, relative)
			smallest = minf(smallest, relative)
	return {"mean": total / maxf(float(count), 1.0), "max": peak, "min": smallest, "count": count}


func test_ring_zero_matches_terrain_border_height_and_edge_color() -> void:
	for size_id: StringName in SIZES:
		var definition: MapDefinition = _definition_for(size_id)
		assert_not_null(definition, "%s definition available" % String(size_id))
		if definition == null:
			continue
		var holder: Node3D = _build_holder(definition)
		var backdrop: Node3D = holder.get_node_or_null("Backdrop") as Node3D
		assert_not_null(backdrop, "%s Backdrop root" % String(size_id))
		if backdrop == null:
			holder.free()
			continue
		var hills: MeshInstance3D = backdrop.get_node_or_null("BackdropHills") as MeshInstance3D
		assert_not_null(hills, "%s BackdropHills exists" % String(size_id))
		if hills == null:
			holder.free()
			continue
		assert_eq(hills.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s hills cast no shadow" % String(size_id))
		assert_true(hills.mesh is ArrayMesh, "%s hills use ArrayMesh" % String(size_id))
		var arrays: Array = _arrays(hills)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] as PackedColorArray
		var stride: int = ValleyBackdrop.RING_SEGMENTS
		assert_true(ValleyBackdrop.RING_OFFSETS.size() >= 10, "%s many concentric rings" % String(size_id))
		assert_true(stride >= 96, "%s dense ring segments" % String(size_id))
		assert_eq(colors.size(), vertices.size(), "%s hills carry vertex colors" % String(size_id))
		var half: Vector2 = definition.ground_size * 0.5
		var max_tuck: float = 0.0
		var bad_height: int = 0
		var bad_lateral: int = 0
		var bad_color: int = 0
		var bad_above: int = 0
		for i: int in range(stride):
			var theta: float = TAU * float(i) / float(stride)
			var r: float = ValleyBackdrop.border_distance(definition, theta)
			var bx: float = clampf(cos(theta) * r, -half.x, half.x)
			var bz: float = clampf(sin(theta) * r, -half.y, half.y)
			var edge_y: float = TerrainShape.height_at(definition, bx, bz)
			var v: Vector3 = vertices[i]
			max_tuck = maxf(max_tuck, edge_y - v.y)
			if absf(v.y - edge_y) > 0.03:
				bad_height += 1
			if v.y > edge_y + 0.0001:
				bad_above += 1
			if Vector2(v.x - bx, v.z - bz).length() > 0.02:
				bad_lateral += 1
			var expected: Color = ValleyBackdrop.terrain_edge_color_at(definition, bx, bz).srgb_to_linear()
			if absf(colors[i].r - expected.r) > 0.01 or absf(colors[i].g - expected.g) > 0.01 or absf(colors[i].b - expected.b) > 0.01:
				bad_color += 1
		assert_eq(bad_height, 0, "%s ring 0 height within 0.03 m of terrain border" % String(size_id))
		assert_eq(bad_above, 0, "%s ring 0 never floats above terrain border" % String(size_id))
		assert_eq(bad_lateral, 0, "%s ring 0 hugs the rectangular border footprint" % String(size_id))
		assert_eq(bad_color, 0, "%s ring 0 carries terrain-edge grass color in linear space" % String(size_id))
		assert_greater(max_tuck, 0.0, "%s ring 0 tucks under the border" % String(size_id))
		assert_less_equal(max_tuck, 0.03, "%s ring 0 tuck bounded by seam tolerance" % String(size_id))
		holder.free()


func test_hills_rise_smoothly_into_horizon_skirt() -> void:
	for size_id: StringName in SIZES:
		var definition: MapDefinition = _definition_for(size_id)
		if definition == null:
			continue
		var holder: Node3D = _build_holder(definition)
		var hills: MeshInstance3D = holder.get_node("Backdrop/BackdropHills") as MeshInstance3D
		var arrays: Array = _arrays(hills)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
		var stride: int = ValleyBackdrop.RING_SEGMENTS
		var offsets: Array[float] = ValleyBackdrop.RING_OFFSETS
		assert_eq(normals.size(), vertices.size(), "%s hills have normals" % String(size_id))
		var bad_normals: int = 0
		for n: Vector3 in normals:
			if absf(n.length() - 1.0) > 0.01 or n.y <= 0.0:
				bad_normals += 1
		assert_eq(bad_normals, 0, "%s hills normals are unit-length and upward (smooth)" % String(size_id))
		var near: Dictionary = _band_stats(definition, vertices, offsets, stride, 0.0, 25.0)
		var foothill: Dictionary = _band_stats(definition, vertices, offsets, stride, 30.0, 72.0)
		var ridge: Dictionary = _band_stats(definition, vertices, offsets, stride, 78.0, 142.0)
		var far: Dictionary = _band_stats(definition, vertices, offsets, stride, 150.0, 245.0)
		var skirt: Dictionary = _band_stats(definition, vertices, offsets, stride, 245.0, 500.0)
		var near_mean: float = float(near["mean"])
		var foothill_mean: float = float(foothill["mean"])
		var ridge_mean: float = float(ridge["mean"])
		var far_mean: float = float(far["mean"])
		var skirt_mean: float = float(skirt["mean"])
		assert_less_equal(float(near["max"]), 1.6, "%s swell within 25 m stays under 1.6 m" % String(size_id))
		assert_greater(float(foothill["max"]), 2.0, "%s foothills rise above 2 m" % String(size_id))
		assert_less_equal(float(foothill["max"]), 8.0, "%s foothill bumps stay bounded" % String(size_id))
		assert_greater_equal_float(foothill_mean, 1.4, "%s foothill band mean rises" % String(size_id))
		assert_less_equal(foothill_mean, 7.0, "%s foothill band mean stays rolling" % String(size_id))
		assert_greater_equal_float(ridge_mean, 5.5, "%s ridge band mean rises" % String(size_id))
		assert_less_equal(float(ridge["max"]), 14.0, "%s ridge band stays under 14 m" % String(size_id))
		assert_greater_equal_float(far_mean, 9.0, "%s far hills mean stays high" % String(size_id))
		assert_less_equal(float(far["max"]), 20.5, "%s far hill peaks stay near 20 m" % String(size_id))
		assert_true(near_mean < foothill_mean and foothill_mean < ridge_mean and ridge_mean < far_mean and far_mean < skirt_mean, "%s hill bands rise monotonically on average" % String(size_id))
		var max_offset: float = -INF
		for v: Vector3 in vertices:
			max_offset = maxf(max_offset, _border_offset(definition, v.x, v.z))
		assert_greater(max_offset, 360.0, "%s horizon skirt reaches at least 360 m past the border" % String(size_id))
		holder.free()


func test_tree_belt_is_dense_mixed_and_grounded_outside_border() -> void:
	for size_id: StringName in SIZES:
		var definition: MapDefinition = _definition_for(size_id)
		if definition == null:
			continue
		var holder: Node3D = _build_holder(definition)
		var backdrop: Node3D = holder.get_node("Backdrop") as Node3D
		var trees: MeshInstance3D = backdrop.get_node_or_null("BackdropTreeLine") as MeshInstance3D
		assert_not_null(trees, "%s BackdropTreeLine exists" % String(size_id))
		if trees == null:
			holder.free()
			continue
		assert_true(trees.mesh is ArrayMesh, "%s tree belt uses ArrayMesh" % String(size_id))
		assert_eq(trees.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s tree belt casts no shadow" % String(size_id))
		var arrays: Array = _arrays(trees)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] as PackedColorArray
		assert_eq(colors.size(), vertices.size(), "%s tree belt carries vertex colors" % String(size_id))
		assert_greater(float(vertices.size()), 20000.0, "%s tree belt is dense (>20k vertices)" % String(size_id))
		var min_outside: float = INF
		var min_offset: float = INF
		var max_offset: float = -INF
		var min_radius: float = INF
		var buried: int = 0
		var too_high: int = 0
		var grounded: int = 0
		var accent_vertices: int = 0
		var conifer_vertices: int = 0
		var max_delta: float = -INF
		var low_sectors: Array[int] = []
		low_sectors.resize(16)
		low_sectors.fill(0)
		for index: int in range(vertices.size()):
			var v: Vector3 = vertices[index]
			min_outside = minf(min_outside, _outside_rect(definition, v.x, v.z))
			min_offset = minf(min_offset, _border_offset(definition, v.x, v.z))
			max_offset = maxf(max_offset, _border_offset(definition, v.x, v.z))
			min_radius = minf(min_radius, Vector2(v.x, v.z).length())
			var delta: float = v.y - ValleyBackdrop.ground_height_at(definition, v.x, v.z)
			max_delta = maxf(max_delta, delta)
			if delta < -0.55:
				buried += 1
			if delta > 10.0:
				too_high += 1
			if delta >= -0.55 and delta <= 0.55:
				grounded += 1
				var sector: int = posmod(int(floor((atan2(v.z, v.x) + PI) / TAU * 16.0)), 16)
				low_sectors[sector] += 1
			var srgb: Color = colors[index].linear_to_srgb()
			var lum: float = (srgb.r + srgb.g + srgb.b) / 3.0
			if srgb.r > srgb.g * 1.12 and srgb.g > srgb.b * 1.15:
				accent_vertices += 1
			if srgb.g > srgb.r * 1.15 and srgb.g > srgb.b * 1.15 and lum < 0.42:
				conifer_vertices += 1
		assert_greater(min_outside, 0.2, "%s every tree vertex sits outside the terrain rectangle" % String(size_id))
		assert_greater(min_offset, 0.2, "%s tree belt keeps a border clearance" % String(size_id))
		assert_greater(min_radius, 20.0, "%s trees stay outside the playable field radius" % String(size_id))
		assert_less_equal(min_offset, 6.0, "%s tree belt starts close to the border" % String(size_id))
		assert_greater(max_offset, 88.0, "%s tree belt reaches the far foothills (~90 m)" % String(size_id))
		assert_less_equal(max_offset, 95.0, "%s tree belt stays within the ~90 m belt budget" % String(size_id))
		assert_eq(buried, 0, "%s no tree vertices sink below the backdrop surface" % String(size_id))
		assert_eq(too_high, 0, "%s no tree vertices float above the belt height budget" % String(size_id))
		assert_greater(float(grounded), float(vertices.size()) * 0.08, "%s tree bases sit on ground_height_at" % String(size_id))
		assert_greater(max_delta, 4.0, "%s trees reach believable canopy heights" % String(size_id))
		assert_less_equal(max_delta, 10.0, "%s tree heights stay bounded" % String(size_id))
		for sector: int in range(16):
			assert_greater(float(low_sectors[sector]), 20.0, "%s grounded trees cover sector %d" % [String(size_id), sector])
		assert_greater(float(accent_vertices), float(vertices.size()) / 25.0, "%s mixed belt includes broadleaf accents" % String(size_id))
		assert_greater(float(conifer_vertices), float(vertices.size()) * 0.30, "%s mixed belt includes layered conifers" % String(size_id))
		holder.free()


func test_far_peaks_are_layered_hazy_and_snow_capped() -> void:
	for size_id: StringName in SIZES:
		var definition: MapDefinition = _definition_for(size_id)
		if definition == null:
			continue
		var holder: Node3D = _build_holder(definition)
		var backdrop: Node3D = holder.get_node("Backdrop") as Node3D
		var peaks: MeshInstance3D = backdrop.get_node_or_null("BackdropPeaks") as MeshInstance3D
		var snow: MeshInstance3D = backdrop.get_node_or_null("BackdropSnowCaps") as MeshInstance3D
		assert_not_null(peaks, "%s BackdropPeaks exists" % String(size_id))
		assert_not_null(snow, "%s BackdropSnowCaps exists" % String(size_id))
		if peaks == null or snow == null:
			holder.free()
			continue
		assert_true(peaks.mesh is ArrayMesh, "%s peaks use ArrayMesh" % String(size_id))
		assert_eq(peaks.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s peaks cast no shadow" % String(size_id))
		var arrays: Array = _arrays(peaks)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] as PackedColorArray
		assert_eq(colors.size(), vertices.size(), "%s peaks carry vertex colors" % String(size_id))
		var min_offset: float = INF
		var max_offset: float = -INF
		var min_radius: float = INF
		var too_close_to_origin: int = 0
		var max_y: float = -INF
		var near_count: int = 0
		var far_count: int = 0
		var near_max_y: float = -INF
		var far_max_y: float = -INF
		var sum := Color(0.0, 0.0, 0.0, 0.0)
		var lum_min: float = INF
		var lum_max: float = -INF
		for index: int in range(vertices.size()):
			var v: Vector3 = vertices[index]
			var offset: float = _border_offset(definition, v.x, v.z)
			var radius: float = Vector2(v.x, v.z).length()
			min_offset = minf(min_offset, offset)
			max_offset = maxf(max_offset, offset)
			min_radius = minf(min_radius, radius)
			if radius <= 28.0:
				too_close_to_origin += 1
			max_y = maxf(max_y, v.y)
			if offset < 160.0:
				near_count += 1
				near_max_y = maxf(near_max_y, v.y)
			else:
				far_count += 1
				far_max_y = maxf(far_max_y, v.y)
			var srgb: Color = colors[index].linear_to_srgb()
			sum.r += srgb.r
			sum.g += srgb.g
			sum.b += srgb.b
			var lum: float = (srgb.r + srgb.g + srgb.b) / 3.0
			lum_min = minf(lum_min, lum)
			lum_max = maxf(lum_max, lum)
		var average := Color(sum.r / float(colors.size()), sum.g / float(colors.size()), sum.b / float(colors.size()))
		assert_eq(too_close_to_origin, 0, "%s peaks keep vertices radius > 28 from origin" % String(size_id))
		assert_greater(min_radius, 28.0, "%s peak ring clears the map core" % String(size_id))
		assert_greater(min_offset, 84.0, "%s no peak base crowds within 85 m of the border" % String(size_id))
		assert_less_equal(max_offset, 262.0, "%s peaks stay within the 260 m ridge band" % String(size_id))
		assert_greater(max_y, 22.0, "%s peaks rise clearly above the horizon" % String(size_id))
		assert_greater(float(near_count), 300.0, "%s near ridge layer has real geometry" % String(size_id))
		assert_greater(float(far_count), 300.0, "%s far massif layer has real geometry" % String(size_id))
		assert_greater(far_max_y, near_max_y + 8.0, "%s far massifs tower over the near ridge" % String(size_id))
		assert_greater(average.b, average.r + 0.08, "%s peaks use hazy blue-grey colors" % String(size_id))
		assert_true(average.g > average.r and average.b >= average.g, "%s peak average stays blue-grey, not navy" % String(size_id))
		assert_greater(average.b, 0.35, "%s peak palette avoids dark navy values" % String(size_id))
		assert_greater((average.r + average.g + average.b) / 3.0, 0.35, "%s peak palette stays hazy/readable" % String(size_id))
		assert_greater(lum_min, 0.15, "%s peak palette has no near-black faces" % String(size_id))
		assert_less_equal(lum_max, 0.9, "%s peak palette never blows out" % String(size_id))
		assert_true(snow.mesh is ArrayMesh, "%s snow caps use ArrayMesh" % String(size_id))
		assert_eq(snow.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s snow caps cast no shadow" % String(size_id))
		var snow_arrays: Array = _arrays(snow)
		var snow_vertices: PackedVector3Array = snow_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var snow_colors: PackedColorArray = snow_arrays[Mesh.ARRAY_COLOR] as PackedColorArray
		assert_eq(snow_colors.size(), snow_vertices.size(), "%s snow caps carry vertex colors" % String(size_id))
		assert_greater(float(snow_vertices.size()), 100.0, "%s snow caps are present on tall peaks" % String(size_id))
		var snow_max_y: float = -INF
		var snow_min_y: float = INF
		var snow_sum := Color(0.0, 0.0, 0.0, 0.0)
		for index: int in range(snow_vertices.size()):
			var sv: Vector3 = snow_vertices[index]
			snow_max_y = maxf(snow_max_y, sv.y)
			snow_min_y = minf(snow_min_y, sv.y)
			assert_greater(_border_offset(definition, sv.x, sv.z), 84.0, "%s snow caps sit on far peaks" % String(size_id))
			var ss: Color = snow_colors[index].linear_to_srgb()
			snow_sum.r += ss.r
			snow_sum.g += ss.g
			snow_sum.b += ss.b
		var snow_avg := Color(snow_sum.r / float(snow_colors.size()), snow_sum.g / float(snow_colors.size()), snow_sum.b / float(snow_colors.size()))
		assert_almost_eq(snow_max_y, max_y, 0.3, "%s snow caps share the tallest summit" % String(size_id))
		assert_greater(snow_min_y, 15.0, "%s snow caps stay on the upper slopes" % String(size_id))
		assert_greater((snow_avg.r + snow_avg.g + snow_avg.b) / 3.0, 0.65, "%s snow caps read as bright snow" % String(size_id))
		assert_less_equal(maxf(snow_avg.r, maxf(snow_avg.g, snow_avg.b)) - minf(snow_avg.r, minf(snow_avg.g, snow_avg.b)), 0.16, "%s snow caps stay neutral/cool" % String(size_id))
		holder.free()


func _cloud_mean_radius(backdrop: Node3D) -> float:
	var clouds: Node3D = backdrop.get_node_or_null("BackdropClouds") as Node3D
	if clouds == null or clouds.get_child_count() == 0:
		return 0.0
	var total: float = 0.0
	for child: Node in clouds.get_children():
		var node := child as Node3D
		if node != null:
			total += Vector2(node.position.x, node.position.z).length()
	return total / float(clouds.get_child_count())


func _max_origin_radius(node: MeshInstance3D) -> float:
	var vertices: PackedVector3Array = _arrays(node)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var best: float = 0.0
	for v: Vector3 in vertices:
		best = maxf(best, Vector2(v.x, v.z).length())
	return best


func test_backdrop_is_deterministic_and_clouds_follow_map_size() -> void:
	var duel: MapDefinition = _definition_for(&"duel")
	var holder_a: Node3D = _build_holder(duel)
	var holder_b: Node3D = _build_holder(duel)
	var backdrop_a: Node3D = holder_a.get_node("Backdrop") as Node3D
	var backdrop_b: Node3D = holder_b.get_node("Backdrop") as Node3D
	assert_eq(backdrop_a.name, "Backdrop", "root keeps the Backdrop name")
	for node_name: String in GRADIENT_NODES + ["BackdropSnowCaps"]:
		var node_a: MeshInstance3D = backdrop_a.get_node_or_null(node_name) as MeshInstance3D
		var node_b: MeshInstance3D = backdrop_b.get_node_or_null(node_name) as MeshInstance3D
		assert_not_null(node_a, "%s exists in deterministic build A" % node_name)
		assert_not_null(node_b, "%s exists in deterministic build B" % node_name)
		if node_a == null or node_b == null:
			continue
		var arrays_a: Array = _arrays(node_a)
		var arrays_b: Array = _arrays(node_b)
		assert_eq(arrays_a[Mesh.ARRAY_VERTEX] as PackedVector3Array, arrays_b[Mesh.ARRAY_VERTEX] as PackedVector3Array, "%s vertices deterministic" % node_name)
		assert_eq(arrays_a[Mesh.ARRAY_NORMAL] as PackedVector3Array, arrays_b[Mesh.ARRAY_NORMAL] as PackedVector3Array, "%s normals deterministic" % node_name)
		assert_eq(arrays_a[Mesh.ARRAY_COLOR] as PackedColorArray, arrays_b[Mesh.ARRAY_COLOR] as PackedColorArray, "%s colors deterministic" % node_name)
	var clouds_a: Node3D = backdrop_a.get_node_or_null("BackdropClouds") as Node3D
	var clouds_b: Node3D = backdrop_b.get_node_or_null("BackdropClouds") as Node3D
	assert_not_null(clouds_a, "BackdropClouds exists")
	if clouds_a == null:
		holder_a.free()
		holder_b.free()
		return
	assert_eq(clouds_a.get_child_count(), 7, "exactly seven low-poly clouds")
	for i: int in range(clouds_a.get_child_count()):
		var cloud: Node3D = clouds_a.get_child(i) as Node3D
		var other: Node3D = clouds_b.get_child(i) as Node3D if i < clouds_b.get_child_count() else null
		assert_not_null(cloud, "cloud %d is a Node3D" % i)
		if cloud == null:
			continue
		assert_eq(String(cloud.name), "Cloud_%02d" % (i + 1), "cloud naming stable")
		if other != null:
			assert_almost_eq(cloud.position.x, other.position.x, 0.001, "cloud %d x deterministic" % i)
			assert_almost_eq(cloud.position.y, other.position.y, 0.001, "cloud %d y deterministic" % i)
			assert_almost_eq(cloud.position.z, other.position.z, 0.001, "cloud %d z deterministic" % i)
		var horizontal: float = Vector2(cloud.position.x, cloud.position.z).length()
		var theta: float = atan2(cloud.position.z, cloud.position.x)
		var offset: float = horizontal - ValleyBackdrop.border_distance(duel, theta)
		assert_greater(offset, 40.0, "cloud %d stays beyond the terrain border sky ring" % i)
		assert_greater(cloud.position.y, 26.0, "cloud %d floats above the horizon" % i)
		assert_eq(cloud.get_child_count(), 4, "cloud %d has four low-poly puffs" % i)
		for puff_node: Node in cloud.get_children():
			var puff := puff_node as MeshInstance3D
			assert_not_null(puff, "cloud puff is a MeshInstance3D")
			if puff == null:
				continue
			assert_true(puff.mesh is SphereMesh, "cloud puff is low-poly sphere geometry")
			assert_eq(puff.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "cloud puffs cast no shadow")
	var duel_cloud_radius: float = _cloud_mean_radius(backdrop_a)
	var duel_trees: int = (_arrays(backdrop_a.get_node("BackdropTreeLine") as MeshInstance3D)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var duel_hill_radius: float = _max_origin_radius(backdrop_a.get_node("BackdropHills") as MeshInstance3D)
	holder_a.free()
	holder_b.free()
	var huge: MapDefinition = _definition_for(&"huge")
	var holder_huge: Node3D = _build_holder(huge)
	var backdrop_huge: Node3D = holder_huge.get_node("Backdrop") as Node3D
	var huge_cloud_radius: float = _cloud_mean_radius(backdrop_huge)
	var huge_trees: int = (_arrays(backdrop_huge.get_node("BackdropTreeLine") as MeshInstance3D)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var huge_hill_radius: float = _max_origin_radius(backdrop_huge.get_node("BackdropHills") as MeshInstance3D)
	assert_greater(huge_cloud_radius, duel_cloud_radius + 25.0, "clouds move outward for the huge preset")
	assert_greater(float(huge_trees), float(duel_trees) * 1.3, "tree belt scales with map perimeter")
	assert_greater(huge_hill_radius, duel_hill_radius + 20.0, "horizon skirt scales with map size")
	holder_huge.free()


func _mesh_colors(node: MeshInstance3D) -> PackedColorArray:
	return _arrays(node)[Mesh.ARRAY_COLOR] as PackedColorArray


func test_biome_remap_tones_backdrop_and_restores_meadow() -> void:
	var definition: MapDefinition = _definition_for(&"duel")
	if definition == null:
		return
	var holder: Node3D = _build_holder(definition)
	var backdrop: Node3D = holder.get_node("Backdrop") as Node3D
	var originals: Dictionary = {}
	for node_name: String in GRADIENT_NODES:
		var node: MeshInstance3D = backdrop.get_node_or_null(node_name) as MeshInstance3D
		assert_not_null(node, "%s exists for remap" % node_name)
		if node != null:
			originals[node_name] = _mesh_colors(node)
	var snow: MeshInstance3D = backdrop.get_node_or_null("BackdropSnowCaps") as MeshInstance3D
	assert_not_null(snow, "snow caps exist for remap")
	var snow_mat: StandardMaterial3D = snow.material_override as StandardMaterial3D if snow != null else null
	assert_not_null(snow_mat, "snow caps carry a material")
	var orig_snow: Color = snow_mat.albedo_color if snow_mat != null else Color.WHITE
	var clouds: Node3D = backdrop.get_node_or_null("BackdropClouds") as Node3D
	assert_not_null(clouds, "clouds exist for remap")
	var cloud_meshes: Array[Node] = clouds.find_children("*", "MeshInstance3D", true, false) if clouds != null else []
	assert_true(not cloud_meshes.is_empty(), "cloud puffs have mesh instances")
	var cloud_mat: StandardMaterial3D = (cloud_meshes[0] as MeshInstance3D).material_override as StandardMaterial3D if not cloud_meshes.is_empty() else null
	assert_not_null(cloud_mat, "cloud material present")
	var orig_cloud: Color = cloud_mat.albedo_color if cloud_mat != null else Color.WHITE
	var remapped_hills: Dictionary = {}
	var ring0_by_biome: Dictionary = {}
	for biome: StringName in REMAP_BIOMES:
		ValleyGround.apply_to_map(holder, definition, biome)
		assert_eq(holder.get_meta(&"biome_id"), biome, "%s biome meta applied" % String(biome))
		for node_name: String in GRADIENT_NODES:
			var node: MeshInstance3D = backdrop.get_node(node_name) as MeshInstance3D
			var original: PackedColorArray = originals[node_name] as PackedColorArray
			var colors: PackedColorArray = _mesh_colors(node)
			assert_eq(colors.size(), original.size(), "%s %s keeps vertex color count" % [String(biome), node_name])
			assert_true(colors != original, "%s %s remaps to non-original colors" % [String(biome), node_name])
			var distinct: Dictionary = {}
			for col: Color in colors:
				distinct[col.to_rgba32()] = true
			assert_greater(float(distinct.size()), 6.0, "%s %s keeps gradient variety" % [String(biome), node_name])
			if node_name == "BackdropHills":
				remapped_hills[biome] = colors
				ring0_by_biome[biome] = colors[0]
				var original_ring0: Color = original[0]
				assert_true(colors[0] != original_ring0, "%s ring 0 gets the biome grass stop" % String(biome))
		var palette: Dictionary = ValleyGround.get_palette(biome)["backdrop"] as Dictionary
		var cloud_tint: Color = palette["cloud"] as Color
		if cloud_mat != null:
			assert_almost_eq(cloud_mat.albedo_color.r, cloud_tint.r, 0.002, "%s cloud tint r" % String(biome))
			assert_almost_eq(cloud_mat.albedo_color.g, cloud_tint.g, 0.002, "%s cloud tint g" % String(biome))
			assert_almost_eq(cloud_mat.albedo_color.b, cloud_tint.b, 0.002, "%s cloud tint b" % String(biome))
			assert_almost_eq(cloud_mat.albedo_color.a, 0.82, 0.002, "%s cloud tint alpha" % String(biome))
		if snow_mat != null:
			if biome == &"desert":
				assert_true(snow_mat.albedo_color.r > snow_mat.albedo_color.b, "desert warms the snow caps")
			else:
				assert_eq(snow_mat.albedo_color, Color.WHITE, "%s keeps neutral snow caps" % String(biome))
	assert_true((remapped_hills[&"forest"] as PackedColorArray) != (remapped_hills[&"desert"] as PackedColorArray), "forest and desert hills differ")
	assert_true((remapped_hills[&"forest"] as PackedColorArray) != (remapped_hills[&"swamp"] as PackedColorArray), "forest and swamp hills differ")
	assert_true((remapped_hills[&"desert"] as PackedColorArray) != (remapped_hills[&"swamp"] as PackedColorArray), "desert and swamp hills differ")
	assert_true((ring0_by_biome[&"forest"] as Color) != (ring0_by_biome[&"desert"] as Color), "ring 0 edge grass differs forest/desert")
	assert_true((ring0_by_biome[&"forest"] as Color) != (ring0_by_biome[&"swamp"] as Color), "ring 0 edge grass differs forest/swamp")
	assert_true((ring0_by_biome[&"desert"] as Color) != (ring0_by_biome[&"swamp"] as Color), "ring 0 edge grass differs desert/swamp")
	ValleyGround.apply_to_map(holder, definition, &"meadow")
	assert_eq(holder.get_meta(&"biome_id"), &"meadow", "meadow meta restored")
	for node_name: String in GRADIENT_NODES:
		var node: MeshInstance3D = backdrop.get_node(node_name) as MeshInstance3D
		assert_eq(_mesh_colors(node), originals[node_name] as PackedColorArray, "meadow restores %s colors exactly" % node_name)
	if cloud_mat != null:
		assert_eq(cloud_mat.albedo_color, orig_cloud, "meadow restores cloud color")
	if snow_mat != null:
		assert_eq(snow_mat.albedo_color, orig_snow, "meadow restores snow material")
	holder.free()


func assert_greater_equal_float(actual: float, threshold: float, message: String = "") -> void:
	assert_true(actual >= threshold, "%s (got %.4f, need >= %.4f)" % [message, actual, threshold])
