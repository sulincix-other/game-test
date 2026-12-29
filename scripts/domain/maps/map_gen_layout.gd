class_name MapGenLayout
extends RefCounted
## Base map template, layout clearing, spawn selection and small tree-species
## helpers for [MapGenerator]'s duel valley generator.

const CONFIG = preload("res://scripts/domain/maps/map_gen_config.gd")


static func _default_template() -> MapDefinition:
	var definition := MapDefinition.new()
	var preset: Dictionary = MapSizePreset.get_preset(MapSizePreset.ID_DUEL)
	var playable: Vector2 = preset["playable_size"] as Vector2
	definition.map_id = &"map.test_valley"
	definition.display_name = "Test Valley"
	definition.ground_size = preset["ground_size"] as Vector2
	definition.playable_bounds = Rect2(-playable * 0.5, playable)
	definition.terrain_subdivisions = int(preset["subdivisions"])
	definition.terrain_hill_height = 1.5
	definition.spawn_position = Vector3(-playable.x * 0.30, 0.0, -playable.y * 0.24)
	definition.nav_agent_radius = 0.75
	definition.nav_agent_height = 2.0
	definition.nav_agent_max_climb = 0.5
	definition.nav_agent_max_slope = 30.0
	definition.nav_cell_size = 0.25
	definition.nav_cell_height = 0.25
	return definition


static func _clear_layout(definition: MapDefinition) -> void:
	definition.water_center = Vector2.ZERO
	definition.water_radius = 0.0
	definition.river_points = PackedVector2Array()
	definition.river_width = 3.0
	definition.river_depth = 0.5
	definition.ford_points = PackedVector2Array()
	definition.ford_radius = CONFIG.FORD_RADIUS * MapSizePreset.get_feature_scale(definition.map_size_id)
	definition.extra_water_centers = PackedVector2Array()
	definition.extra_water_radii = PackedFloat32Array()
	definition.land_centers = PackedVector2Array()
	definition.land_radii = PackedFloat32Array()
	definition.map_type_id = MapArchetypeRegistry.DEFAULT_ID
	definition.ridge_centers = PackedVector2Array()
	definition.ridge_radius = 3.2
	definition.ridge_height = 1.9
	definition.pass_points = PackedVector2Array()
	definition.opposing_spawn = Vector3.ZERO
	definition.forest_centers = PackedVector2Array()
	definition.forest_radii = PackedFloat32Array()
	definition.forest_themes = PackedStringArray()
	MapMountainLayout.clear(definition)


static func _pick_spawn(definition: MapDefinition, base_spawn: Vector2, rng: RandomNumberGenerator) -> Vector2:
	var bounds: Rect2 = definition.playable_bounds.grow(-3.0)
	for _attempt: int in range(24):
		var angle: float = rng.randf_range(0.0, TAU)
		var distance: float = rng.randf_range(0.0, 3.2)
		var candidate: Vector2 = base_spawn + Vector2(cos(angle), sin(angle)) * distance
		if bounds.has_point(candidate):
			return candidate
	return base_spawn if bounds.has_point(base_spawn) else Vector2.INF


static func _pick_opposing_spawn(bounds: Rect2, center: Vector2, spawn: Vector2, rng: RandomNumberGenerator) -> Vector2:
	var inner: Rect2 = bounds.grow(-3.2)
	var away: Vector2 = center - spawn
	var base_dist: float = away.length()
	var base_dir: Vector2 = away / base_dist if base_dist > 0.0001 else Vector2.RIGHT
	var perp := Vector2(-base_dir.y, base_dir.x)
	var min_sep: float = maxf(14.0, minf(bounds.size.x, bounds.size.y) * 0.55)
	for _attempt: int in range(60):
		var radius: float = clampf(base_dist + rng.randf_range(-2.5, 2.5), 4.0, 400.0)
		var lateral: float = rng.randf_range(-3.0, 3.0)
		var candidate: Vector2 = center + base_dir * radius + perp * lateral
		if not inner.has_point(candidate):
			candidate = center + base_dir * radius
			if not inner.has_point(candidate):
				continue
		if candidate.distance_to(spawn) < min_sep:
			continue
		return candidate
	return Vector2.INF


static func _opposing_xz(definition: MapDefinition) -> Vector2:
	if definition.opposing_spawn != Vector3.ZERO:
		return Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z)
	var bounds: Rect2 = definition.playable_bounds
	var center: Vector2 = bounds.position + bounds.size * 0.5
	var spawn := Vector2(definition.spawn_position.x, definition.spawn_position.z)
	var toward: Vector2 = center - spawn
	var dir: Vector2 = toward.normalized() if toward.length_squared() > 0.0001 else Vector2.RIGHT
	return center + dir * 5.0
