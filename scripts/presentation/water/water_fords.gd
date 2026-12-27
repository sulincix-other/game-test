class_name WaterFords
extends RefCounted
## Ford shallows + stepping stones builder for [ValleyWater]. Pure presentation.

static func _ford_cross_dir(definition: MapDefinition, ford: Vector2) -> Vector2:
	var points: PackedVector2Array = definition.river_points
	var best_tangent := Vector2.RIGHT
	var best_dist: float = INF
	for index: int in range(points.size() - 1):
		var a: Vector2 = points[index]
		var b: Vector2 = points[index + 1]
		var ab: Vector2 = b - a
		var length_sq: float = ab.length_squared()
		if length_sq <= 0.000001:
			continue
		var t: float = clampf((ford - a).dot(ab) / length_sq, 0.0, 1.0)
		var dist: float = ford.distance_to(a + ab * t)
		if dist < best_dist:
			best_dist = dist
			best_tangent = ab.normalized()
	return Vector2(-best_tangent.y, best_tangent.x)
static func _add_shallows(parent: Node3D, definition: MapDefinition, node_name: String, ford: Vector2, index: int, rng: RandomNumberGenerator) -> void:
	var radius: float = maxf(definition.ford_radius, 0.6)
	var cross_dir: Vector2 = _ford_cross_dir(definition, ford)
	var flow_dir: Vector2 = Vector2(-cross_dir.y, cross_dir.x)
	var half_cross: float = radius * 1.12
	var half_flow: float = maxf(radius * 0.98, definition.river_width * 0.5 + 0.72)
	var y: float = definition.water_level + ValleyWater.FORD_SURFACE_LIFT
	var phase: float = rng.randf() * TAU
	var segments: int = 24
	var rings: Array[float] = [0.0, 0.55, 0.86, 1.0, 1.06, 1.15]
	var ring_alpha: Array[float] = [0.58, 0.52, 0.4, 0.24, 0.08, 0.0]
	var a_col: Color = ValleyWater.FORD_SAND.lightened(0.08).lerp(ValleyWater.FORD_AQUA, 0.22)
	var b_col: Color = ValleyWater.FORD_SAND.lightened(0.06).lerp(ValleyWater.FORD_AQUA, 0.52)
	var ring_colors: Array[Color] = [a_col, a_col, b_col, ValleyWater.FORD_AQUA, ValleyWater.FORD_AQUA.lightened(0.18), ValleyWater.FORD_AQUA.lightened(0.3)]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rims: Array = []
	for ring_index: int in range(1, rings.size()):
		var ring: Array[Vector3] = []
		for i: int in range(segments):
			var angle: float = TAU * float(i) / float(segments)
			var lobe: float = 0.93 + 0.08 * sin(angle * 3.0 + phase) + 0.045 * sin(angle * 5.0 - phase * 1.6 + float(index))
			var local_x: float = cos(angle) * half_cross * float(rings[ring_index]) * lobe
			var local_z: float = sin(angle) * half_flow * float(rings[ring_index]) * lobe
			var p: Vector2 = ford + cross_dir * local_x + flow_dir * local_z
			ring.append(Vector3(p.x, y, p.y))
		rims.append(ring)
	var hub_vec: Vector2 = ford
	var hub := Vector3(hub_vec.x, y, hub_vec.y)
	for ring_index: int in range(rims.size()):
		var col_a: Color = ValleyWater._with_alpha(ring_colors[ring_index], float(ring_alpha[ring_index]))
		var col_b: Color = ValleyWater._with_alpha(ring_colors[ring_index + 1], float(ring_alpha[ring_index + 1]))
		for i: int in range(segments):
			var j: int = (i + 1) % segments
			if ring_index == 0:
				ValleyWater._up_tri(surface, hub, rims[0][i], rims[0][j], col_b, col_b, col_b)
			else:
				ValleyWater._up_tri(surface, rims[ring_index - 1][i], rims[ring_index][i], rims[ring_index][j], col_a, col_b, col_b)
				ValleyWater._up_tri(surface, rims[ring_index - 1][i], rims[ring_index][j], rims[ring_index - 1][j], col_a, col_b, col_a)
	ValleyWater._add_mesh_node(parent, node_name, surface, ValleyWater.water_material())
static func build(container: Node3D, definition: MapDefinition, spawns: Array[Vector2], seed_value: int) -> int:
	if definition.ford_points.is_empty():
		return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_value) * 2654435 + 13033
	var ford_root := Node3D.new()
	ford_root.name = "Fords"
	container.add_child(ford_root)
	var stone_surface := SurfaceTool.new()
	stone_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stones_total: int = 0
	var built: int = 0
	for index: int in range(definition.ford_points.size()):
		var ford: Vector2 = definition.ford_points[index]
		if not ford.is_finite():
			continue
		var radius: float = clampf(definition.ford_radius, 0.5, 4.0)
		var ford_ok: bool = ValleyWater._clear_of_spawns(ford, spawns, ValleyWater.SPAWN_CLEARANCE + radius * 1.35)
		if ford_ok:
			_add_shallows(ford_root, definition, "FordShallows_%02d" % (index + 1), ford, index, rng)
			built += 1
		var cross_dir: Vector2 = _ford_cross_dir(definition, ford)
		var flow_dir := Vector2(-cross_dir.y, cross_dir.x)
		# Low sandy sandbars peeking above the shallow crossing.
		for bar_index: int in range(3):
			var bar_side: float = -1.0 if bar_index == 0 else 1.0
			var bar_along: float = rng.randf_range(0.45, 0.85) * radius * bar_side if bar_index < 2 else rng.randf_range(-0.3, 0.3)
			var bar_lateral: float = rng.randf_range(-0.55, 0.55) if bar_index < 2 else rng.randf_range(-0.45, 0.45)
			var bar_spot: Vector2 = ford + cross_dir * (bar_along + bar_lateral) + flow_dir * rng.randf_range(-0.35, 0.35)
			if not ValleyWater._clear_of_spawns(bar_spot, spawns, ValleyWater.SPAWN_CLEARANCE + 1.1):
				continue
			var bar_radius: float = rng.randf_range(0.34, 0.54)
			var bar_tint: float = rng.randf_range(0.96, 1.06)
			ValleyWater._add_rock_blob(stone_surface, Vector3(bar_spot.x, definition.water_level + 0.065, bar_spot.y), bar_radius, Vector3(1.25, 0.1, 0.88), rng.randi_range(0, 999), ValleyWater._tint(ValleyWater.FORD_SAND, bar_tint * 0.9), ValleyWater._tint(ValleyWater.FORD_SAND.lightened(0.1), bar_tint), ValleyWater._tint(ValleyWater.FORD_SAND.lightened(0.3), bar_tint), 0.12, false)
			stones_total += 1
		# A stepping line of protruding stones across the channel.
		var stone_count: int = rng.randi_range(5, 7)
		for stone_index: int in range(stone_count):
			var along: float = (float(stone_index) - float(stone_count - 1) * 0.5) * (radius * 0.5)
			var drift: float = rng.randf_range(-0.2, 0.2)
			var spot: Vector2 = ford + cross_dir * along + flow_dir * drift
			if not ValleyWater._clear_of_spawns(spot, spawns, ValleyWater.SPAWN_CLEARANCE + 0.55):
				continue
			var stone_radius: float = rng.randf_range(0.2, 0.31)
			var center_y: float = definition.water_level + 0.05 + stone_radius * 0.2
			var col_tint: float = rng.randf_range(0.98, 1.1)
			ValleyWater._add_rock_blob(stone_surface, Vector3(spot.x, center_y, spot.y), stone_radius, Vector3(1.2, 0.62, 0.94), rng.randi_range(0, 999), ValleyWater.STONE_MID, ValleyWater._tint(ValleyWater.STONE_LIGHT, col_tint), ValleyWater._tint(ValleyWater.STONE_LIGHT.lightened(0.14), col_tint), 0.15, false)
			stones_total += 1
		for pebble_index: int in range(5):
			var angle: float = rng.randf() * TAU
			var spot: Vector2 = ford + Vector2(cos(angle), sin(angle)) * radius * rng.randf_range(0.6, 0.98)
			if not ValleyWater._clear_of_spawns(spot, spawns, ValleyWater.SPAWN_CLEARANCE + 0.6):
				continue
			ValleyWater._add_pebble_cluster(stone_surface, definition, spot, rng.randi_range(1, 2), rng)
			stones_total += 1
	if stones_total > 0:
		ValleyWater._add_mesh_node(ford_root, "FordStones", stone_surface, ValleyWater.vertex_material())
	container.set_meta("ford_stone_groups", stones_total)
	return built
