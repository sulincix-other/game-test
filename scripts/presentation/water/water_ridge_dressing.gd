class_name WaterRidgeDressing
extends RefCounted
## Ridge outcrops + worn pass trail builder for [ValleyWater]. Pure presentation.

static func _build_pass_trail(container: Node3D, definition: MapDefinition, spawns: Array[Vector2], rng: RandomNumberGenerator) -> void:
	if definition.pass_points.is_empty():
		return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pieces: int = 0
	for pass_index: int in range(definition.pass_points.size()):
		var pass_point: Vector2 = definition.pass_points[pass_index]
		if not pass_point.is_finite() or not ValleyWater._clear_of_spawns(pass_point, spawns, ValleyWater.SPAWN_CLEARANCE + 0.3):
			continue
		if TerrainShape.is_water(definition, pass_point.x, pass_point.y, -0.2):
			continue
		var pass_ground: float = TerrainShape.height_at(definition, pass_point.x, pass_point.y)
		if not is_finite(pass_ground) or pass_ground < definition.water_level - 0.4:
			continue
		var corridor := Vector2(0.86, 0.51)
		var nearest_ridge := Vector2(INF, INF)
		for ridge: Vector2 in definition.ridge_centers:
			if ridge.is_finite() and (not nearest_ridge.is_finite() or pass_point.distance_to(ridge) < pass_point.distance_to(nearest_ridge)):
				nearest_ridge = ridge
		if nearest_ridge.is_finite():
			var delta: Vector2 = pass_point - nearest_ridge
			if delta.length_squared() > 0.04:
				corridor = Vector2(-delta.y, delta.x).normalized()
		var lateral: Vector2 = Vector2(-corridor.y, corridor.x)
		var steps: int = 8
		var half_len: float = 2.1
		var left: Array[Vector3] = []
		var right: Array[Vector3] = []
		var mid: Array[Vector3] = []
		var valid: bool = true
		for step: int in range(steps + 1):
			var t: float = -half_len + 2.0 * half_len * float(step) / float(steps)
			var wobble: float = sin(t * 1.3 + float(pass_index) * 2.1) * 0.24
			var center2: Vector2 = pass_point + corridor * t + lateral * wobble
			var half_w: float = 0.44 + 0.11 * sin(t * 1.8 + 0.7) + 0.04 * sin(t * 4.3)
			var p_left: Vector2 = center2 - lateral * half_w + corridor * rng.randf_range(-0.08, 0.08)
			var p_right: Vector2 = center2 + lateral * half_w + corridor * rng.randf_range(-0.08, 0.08)
			if not ValleyWater._clear_of_spawns(p_left, spawns, ValleyWater.SPAWN_CLEARANCE + 0.3) or not ValleyWater._clear_of_spawns(p_right, spawns, ValleyWater.SPAWN_CLEARANCE + 0.3) or not ValleyWater._clear_of_spawns(center2, spawns, ValleyWater.SPAWN_CLEARANCE + 0.3):
				valid = false
				break
			if TerrainShape.is_water(definition, p_left.x, p_left.y, -0.35) or TerrainShape.is_water(definition, p_right.x, p_right.y, -0.35):
				valid = false
				break
			left.append(Vector3(p_left.x, TerrainShape.height_at(definition, p_left.x, p_left.y) + 0.06, p_left.y))
			right.append(Vector3(p_right.x, TerrainShape.height_at(definition, p_right.x, p_right.y) + 0.06, p_right.y))
			mid.append(Vector3(center2.x, TerrainShape.height_at(definition, center2.x, center2.y) + 0.07, center2.y))
		if not valid:
			continue
		for step: int in range(steps):
			var c_l0: Color = ValleyWater._tint(ValleyWater.TRAIL_DARK, rng.randf_range(0.92, 1.06))
			var c_l1: Color = ValleyWater._tint(ValleyWater.TRAIL_LIGHT, rng.randf_range(0.94, 1.06))
			var c_e0: Color = ValleyWater._tint(ValleyWater.TRAIL_EARTH, rng.randf_range(0.94, 1.06))
			var c_e1: Color = ValleyWater._tint(ValleyWater.TRAIL_EARTH, rng.randf_range(0.94, 1.06))
			ValleyWater._up_tri(surface, left[step], mid[step], mid[step + 1], c_l0, c_l1, c_l1)
			ValleyWater._up_tri(surface, left[step], mid[step + 1], left[step + 1], c_l0, c_l1, c_e0)
			ValleyWater._up_tri(surface, mid[step], right[step], right[step + 1], c_l1, c_e0, c_e1)
			ValleyWater._up_tri(surface, mid[step], right[step + 1], mid[step + 1], c_l1, c_e1, c_l1)
		pieces += 1
	if pieces > 0:
		ValleyWater._add_mesh_node(container, "PassTrail", surface, ValleyWater.vertex_material())
	container.set_meta("pass_trail_pieces", pieces)
static func build(container: Node3D, definition: MapDefinition, spawns: Array[Vector2], seed_value: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_value) * 2654435 + 16061
	var ridge_count: int = 0
	if not definition.ridge_centers.is_empty():
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rocks: int = 0
		var ridge_radius: float = maxf(definition.ridge_radius, 0.8)
		for ridge: Vector2 in definition.ridge_centers:
			if not ridge.is_finite():
				continue
			var away := Vector2.RIGHT
			var nearest_pass := Vector2(INF, INF)
			for pass_point: Vector2 in definition.pass_points:
				if pass_point.is_finite() and (not nearest_pass.is_finite() or ridge.distance_to(pass_point) < ridge.distance_to(nearest_pass)):
					nearest_pass = pass_point
			if nearest_pass.is_finite():
				var delta: Vector2 = ridge - nearest_pass
				if delta.length_squared() > 0.04:
					away = delta.normalized()
			var perp: Vector2 = Vector2(-away.y, away.x)
			for cluster: int in range(5):
				var u: float = (float(cluster) + 0.5) / 5.0 * 2.0 - 1.0
				var back: float = 0.24 + 0.34 * (1.0 - absf(u)) + rng.randf_range(-0.06, 0.06)
				var spot: Vector2 = ridge + (away * back + perp * u * 0.64) * ridge_radius
				if not ValleyWater._clear_of_spawns(spot, spawns, ValleyWater.RIDGE_SPAWN_CLEARANCE + 1.7) or not definition.playable_bounds.grow(-0.8).has_point(spot):
					continue
				var near_pass: bool = false
				for pass_point: Vector2 in definition.pass_points:
					if spot.distance_to(pass_point) < 2.0:
						near_pass = true
						break
				if near_pass or TerrainShape.is_water(definition, spot.x, spot.y, -0.45):
					continue
				var ground: float = TerrainShape.height_at(definition, spot.x, spot.y)
				if ground < definition.water_level + 0.06 and definition.water_radius > 0.0:
					continue
				var base_radius: float = rng.randf_range(0.5, 0.78) * clampf(ridge_radius / 2.9, 0.8, 1.35)
				ValleyWater._add_rock_blob(surface, Vector3(spot.x, ground + base_radius * 0.46, spot.y), base_radius, Vector3(1.22, 0.62, 0.98), rng.randi_range(0, 999), ValleyWater.STONE_MID, ValleyWater.STONE_LIGHT, ValleyWater.STONE_LIGHT.lightened(0.05), 0.12, true)
				rocks += 1
				for _chunk: int in range(rng.randi_range(1, 2)):
					var sub_angle: float = rng.randf() * TAU
					var sub_spot: Vector2 = spot + Vector2(cos(sub_angle), sin(sub_angle)) * base_radius * rng.randf_range(0.95, 1.45)
					if not ValleyWater._clear_of_spawns(sub_spot, spawns, ValleyWater.RIDGE_SPAWN_CLEARANCE + 1.1) or TerrainShape.is_water(definition, sub_spot.x, sub_spot.y, -0.45):
						continue
					var sub_ground: float = TerrainShape.height_at(definition, sub_spot.x, sub_spot.y)
					var sub_radius: float = base_radius * rng.randf_range(0.45, 0.62)
					ValleyWater._add_rock_blob(surface, Vector3(sub_spot.x, sub_ground + sub_radius * 0.32, sub_spot.y), sub_radius, Vector3(1.15, 0.68, 1.0), rng.randi_range(0, 999), ValleyWater.STONE_MID, ValleyWater.STONE_LIGHT, ValleyWater.STONE_LIGHT.lightened(0.05), 0.14, true)
					rocks += 1
			ridge_count += 1
		if rocks > 0:
			ValleyWater._add_mesh_node(container, "RidgeOutcrops", surface, ValleyWater.vertex_material())
		container.set_meta("ridge_rock_count", rocks)
	_build_pass_trail(container, definition, spawns, rng)
	return ridge_count
