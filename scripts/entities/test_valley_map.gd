class_name TestValleyMap
extends Node3D
## Builds the compact low-poly test valley from a MapDefinition at runtime.
##
## Every mesh is a project-owned primitive placeholder (no external assets).
## Static colliders live under NavigationRegion3D so the navigation mesh can be
## baked from physical geometry without a renderer. Deep water cells are skipped
## from the land collision mesh while fords stay walkable; decorative water,
## ford markers and forests live outside the navigation region and collide with
## nothing.

signal map_ready()

const GRASS_LOW := Color("#4c7a3f")
const GRASS_MID := Color("#6c9150")
const GRASS_DRY := Color("#9aa25f")
const GRASS_LUSH := Color("#5d8a44")
const EARTH := Color("#96794f")
const EARTH_TRAIL := Color("#a68a5c")
const ROCK_TINT := Color("#8f8471")
const ROCK_COLOR := Color("#8a8172")
const TRUNK_COLOR := Color("#5a4030")
const PINE_DARK := Color("#28583c")
const PINE_LIGHT := Color("#3f7a4f")
const BANNER_BLUE := Color("#3f7fbf")
const BANNER_GOLD := Color("#d8b45a")
const TRAIL_POINTS: Array[Vector2] = [
	Vector2(-8.0, -6.0), Vector2(-5.2, -3.8), Vector2(-1.8, -1.2),
	Vector2(1.6, 0.6), Vector2(5.0, 2.8), Vector2(8.8, 4.6), Vector2(12.5, 5.2),
]
const SPAWN_CLEARING_RADIUS: float = 3.6
const LEGACY_OPPOSING_DISTANCE_FROM_CENTER: float = 5.0
const WATER_SEGMENTS: int = 48
const WATER_EDGE_OVERDRAW: float = 0.25
const RIVER_SUBDIVISIONS: int = 4
const PROP_WATER_CLEARANCE: float = 1.2
const PROP_SAFE_INSET: float = 1.6
const PROP_PASS_CLEARANCE: float = 2.2
const COLLISION_SUBDIVISION: int = 3
const FORESTS_SCRIPT_PATH: String = "res://scripts/presentation/environment/valley_forests.gd"
const GROUND_SCRIPT_PATH: String = "res://scripts/presentation/environment/valley_ground.gd"
const WATER_SCRIPT_PATH: String = "res://scripts/presentation/environment/valley_water.gd"
const LEGACY_WATER_NODES: Array[String] = ["WaterSurface", "RiverSurface", "FordMarkers", "RidgeRocks"]
const FALLBACK_FOREST_MIN_TREES: int = 10
const FALLBACK_FOREST_MAX_TREES: int = 16

@export var definition: MapDefinition

var _navigation_region: NavigationRegion3D
var _terrain_body: StaticBody3D
var _terrain_material: StandardMaterial3D
var _rock_material: StandardMaterial3D
var _trunk_material: StandardMaterial3D
var _pine_dark_material: StandardMaterial3D
var _pine_light_material: StandardMaterial3D
var _water_material: StandardMaterial3D
var _ford_material: StandardMaterial3D


func _ready() -> void:
	_navigation_region = $NavigationRegion3D as NavigationRegion3D
	_rebuild_all()
	map_ready.emit()


# --- Public API -------------------------------------------------------------

func get_definition() -> MapDefinition:
	return definition


func has_water() -> bool:
	return definition != null and definition.has_water()


func get_water_surface_y() -> float:
	if definition == null:
		return 0.0
	return TerrainShape.water_surface_y(definition)


func get_forest_zones() -> Array[Dictionary]:
	return MapGenerator.get_forest_zones(definition)


func get_generated_resource_layout() -> Array[Dictionary]:
	return MapGenerator.build_resource_layout(definition)


## Rebuilds terrain, props, forests, dressing, water and navigation from a new
## definition (used for seed switching).
func rebuild_for_definition(new_definition: MapDefinition) -> void:
	if new_definition == null:
		push_error("TestValleyMap.rebuild_for_definition requires a MapDefinition.")
		return
	definition = new_definition
	if _navigation_region == null:
		_navigation_region = get_node_or_null("NavigationRegion3D") as NavigationRegion3D
	_rebuild_all()
	map_ready.emit()


## Spawn point resolved against the generated terrain height.
func get_spawn_position() -> Vector3:
	if definition == null:
		return Vector3.ZERO
	return Vector3(
		definition.spawn_position.x,
		TerrainShape.height_at(definition, definition.spawn_position.x, definition.spawn_position.z),
		definition.spawn_position.z,
	)


func get_playable_bounds() -> Rect2:
	return definition.playable_bounds if definition != null else Rect2()


## All spawn points for the active map definition, ground-projected. Legacy
## two-player maps return `[spawn, opposing]`.
func get_spawn_positions() -> Array[Vector3]:
	var result: Array[Vector3] = []
	if definition == null:
		return result
	if not definition.spawn_points.is_empty():
		for point: Vector2 in definition.spawn_points:
			result.append(_ground_point(point))
		return result
	result.append(get_spawn_position())
	result.append(get_opposing_spawn_position())
	return result


## Ground-projected spawn for 1-based [param player_id], clamped to the
## available spawn slots (player 1 is always the first spawn).
func get_spawn_position_for(player_id: int) -> Vector3:
	var positions: Array[Vector3] = get_spawn_positions()
	if positions.is_empty():
		return Vector3.ZERO
	return positions[clampi(player_id - 1, 0, positions.size() - 1)]


func get_player_capacity() -> int:
	return definition.player_capacity if definition != null else 0


func get_map_size_id() -> StringName:
	return definition.map_size_id if definition != null else &"duel"


## Spawn point for the opposing side: explicit opposing_spawn when authored,
## else the legacy mirror formula across the playable bounds centre.
func get_opposing_spawn_position() -> Vector3:
	if definition == null:
		return Vector3.ZERO
	if definition.opposing_spawn != Vector3.ZERO:
		return _ground_point(Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z))
	var center: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
	var spawn_xz: Vector2 = Vector2(definition.spawn_position.x, definition.spawn_position.z)
	var toward_center: Vector2 = center - spawn_xz
	var direction: Vector2 = toward_center.normalized() if toward_center.length_squared() > 0.0001 else Vector2.RIGHT
	var opposing: Vector2 = center + direction * LEGACY_OPPOSING_DISTANCE_FROM_CENTER
	opposing.x = clampf(opposing.x, definition.playable_bounds.position.x, definition.playable_bounds.end.x)
	opposing.y = clampf(opposing.y, definition.playable_bounds.position.y, definition.playable_bounds.end.y)
	return _ground_point(opposing)


func get_navigation_region() -> NavigationRegion3D:
	return _navigation_region


func get_ground_height(world_position: Vector3) -> float:
	if definition == null:
		return 0.0
	return TerrainShape.snapped_height_at(definition, world_position)


## True when (x, z) is inside a deep-water cell skipped by the land collider.
func is_land_cell_water(x: float, z: float) -> bool:
	if definition == null:
		return false
	return TerrainShape.is_water(definition, x, z, -0.15)


# --- Build lifecycle --------------------------------------------------------

func _validate_definition() -> bool:
	if definition == null:
		push_error("TestValleyMap requires a MapDefinition.")
		return false
	var errors: PackedStringArray = definition.validate()
	if not errors.is_empty():
		push_error("Invalid MapDefinition: %s" % "; ".join(errors))
		return false
	if _navigation_region == null:
		push_error("TestValleyMap is missing its NavigationRegion3D child.")
		return false
	return true


func _clear_generated() -> void:
	if _navigation_region != null:
		for child: Node in _navigation_region.get_children():
			_navigation_region.remove_child(child)
			child.free()
		_navigation_region.navigation_mesh = null
	for child: Node in get_children():
		if child == _navigation_region:
			continue
		remove_child(child)
		child.free()
	_terrain_body = null


func _rebuild_all() -> void:
	if not _validate_definition():
		return
	_clear_generated()
	_terrain_material = _make_material(Color.WHITE, true)
	_build_terrain()
	_build_water()
	_build_props()
	_build_forests()
	_build_ridge_dressing()
	ValleyMountains.build(self, definition)
	ValleyBackdrop.build(definition, self)
	ValleyDressing.build(definition, self)
	_build_water_polish()
	_bake_navigation()
	_apply_biome_ground()


## Replaces the flat legacy lake/river/ford/ridge meshes with the polished
## presentation-only `WaterPolish` container when ValleyWater is available.
func _build_water_polish() -> void:
	if ResourceLoader.exists(WATER_SCRIPT_PATH):
		var water_script: GDScript = load(WATER_SCRIPT_PATH) as GDScript
		if water_script != null:
			water_script.call("build", self, definition, definition.terrain_seed)
	if get_node_or_null("WaterPolish") == null:
		return
	for node_name: String in LEGACY_WATER_NODES:
		var legacy: Node = get_node_or_null(node_name)
		if legacy is Node3D:
			(legacy as Node3D).visible = false


## Applies the presentation-only biome restyle when ValleyGround is present.
func _apply_biome_ground() -> void:
	if not ResourceLoader.exists(GROUND_SCRIPT_PATH):
		return
	var ground_script: GDScript = load(GROUND_SCRIPT_PATH) as GDScript
	if ground_script == null:
		return
	for entry: Dictionary in ground_script.get_script_method_list():
		if String(entry.get("name", "")) == "apply_to_map":
			ground_script.call("apply_to_map", self, definition)
			return


# --- Terrain ----------------------------------------------------------------

func _build_terrain() -> void:
	# Feature maps build a finer visual grid so cliff skirts read as sharp
	# low-poly rock; legacy maps keep the authored subdivision count unchanged.
	var subdivisions: int = ValleyMountains.terrain_grid_subdivisions(definition)
	var half: Vector2 = definition.ground_size * 0.5
	var cell: Vector2 = Vector2(
		definition.ground_size.x / float(subdivisions),
		definition.ground_size.y / float(subdivisions)
	)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz: int in range(subdivisions):
		for ix: int in range(subdivisions):
			var x0: float = -half.x + float(ix) * cell.x
			var z0: float = -half.y + float(iz) * cell.y
			var x1: float = x0 + cell.x
			var z1: float = z0 + cell.y
			var p00: Vector3 = Vector3(x0, TerrainShape.height_at(definition, x0, z0), z0)
			var p10: Vector3 = Vector3(x1, TerrainShape.height_at(definition, x1, z0), z0)
			var p01: Vector3 = Vector3(x0, TerrainShape.height_at(definition, x0, z1), z1)
			var p11: Vector3 = Vector3(x1, TerrainShape.height_at(definition, x1, z1), z1)
			var cell_color: Color = _terrain_color(x0 + cell.x * 0.5, z0 + cell.y * 0.5, p00.y, p10.y, p01.y, p11.y)
			if (ix + iz) % 2 == 0:
				_add_triangle(surface, p00, p10, p01, _face_color(cell_color, p00, p10, p01, ix, iz, 0))
				_add_triangle(surface, p10, p11, p01, _face_color(cell_color, p10, p11, p01, ix, iz, 1))
			else:
				_add_triangle(surface, p00, p10, p11, _face_color(cell_color, p00, p10, p11, ix, iz, 0))
				_add_triangle(surface, p00, p11, p01, _face_color(cell_color, p00, p11, p01, ix, iz, 1))
	surface.generate_normals()
	var terrain_mesh: ArrayMesh = surface.commit()
	_terrain_body = StaticBody3D.new()
	_terrain_body.name = "TerrainBody"
	_terrain_body.collision_layer = CollisionLayers.WORLD
	_terrain_body.collision_mask = 0
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh"
	mesh_instance.mesh = terrain_mesh
	mesh_instance.material_override = _terrain_material
	_terrain_body.add_child(mesh_instance)
	var collision := CollisionShape3D.new()
	collision.name = "TerrainCollision"
	collision.shape = _build_terrain_collision_mesh().create_trimesh_shape()
	_terrain_body.add_child(collision)
	_navigation_region.add_child(_terrain_body)


## Finer land collision mesh that omits cells over deep water (fords remain
## walkable because is_water excludes the ford core). Visual terrain mesh above
## still includes the full lake/river basins.
func _build_terrain_collision_mesh() -> ArrayMesh:
	var subdivisions: int = definition.terrain_subdivisions * COLLISION_SUBDIVISION
	var half: Vector2 = definition.ground_size * 0.5
	var cell: Vector2 = Vector2(
		definition.ground_size.x / float(subdivisions),
		definition.ground_size.y / float(subdivisions)
	)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz: int in range(subdivisions):
		for ix: int in range(subdivisions):
			var cx: float = -half.x + (float(ix) + 0.5) * cell.x
			var cz: float = -half.y + (float(iz) + 0.5) * cell.y
			if TerrainShape.is_water(definition, cx, cz, -0.15) and not TerrainShape.is_ford(definition, cx, cz):
				continue
			var x0: float = -half.x + float(ix) * cell.x
			var z0: float = -half.y + float(iz) * cell.y
			var x1: float = x0 + cell.x
			var z1: float = z0 + cell.y
			var p00: Vector3 = Vector3(x0, TerrainShape.height_at(definition, x0, z0), z0)
			var p10: Vector3 = Vector3(x1, TerrainShape.height_at(definition, x1, z0), z0)
			var p01: Vector3 = Vector3(x0, TerrainShape.height_at(definition, x0, z1), z1)
			var p11: Vector3 = Vector3(x1, TerrainShape.height_at(definition, x1, z1), z1)
			if (ix + iz) % 2 == 0:
				_add_plain_triangle(surface, p00, p10, p01)
				_add_plain_triangle(surface, p10, p11, p01)
			else:
				_add_plain_triangle(surface, p00, p10, p11)
				_add_plain_triangle(surface, p00, p11, p01)
	return surface.commit()


func _add_plain_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)


# --- Water surfaces & ford markers -----------------------------------------

func _make_water_material(color: Color, emission: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.2
	material.metallic = 0.0
	material.emission_enabled = true
	material.emission = emission
	material.emission_energy_multiplier = 0.35
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _build_water() -> void:
	_water_material = _make_water_material(Color(0.16, 0.44, 0.56, 0.72), Color(0.05, 0.18, 0.24))
	_ford_material = _make_water_material(Color(0.68, 0.6, 0.44, 0.52), Color(0.1, 0.09, 0.06))
	if definition.water_radius > 0.0:
		_add_lake_surface()
	if definition.river_points.size() >= 2:
		_add_river_surface()
	_add_ford_markers()


func _add_lake_surface() -> void:
	var y: float = definition.water_level
	var center: Vector2 = definition.water_center
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array[Vector3] = []
	for index: int in range(WATER_SEGMENTS):
		var angle: float = TAU * float(index) / float(WATER_SEGMENTS)
		var radius: float = TerrainShape.water_edge_radius(definition, angle) + WATER_EDGE_OVERDRAW
		ring.append(Vector3(center.x + cos(angle) * radius, y, center.y + sin(angle) * radius))
	var hub := Vector3(center.x, y, center.y)
	for index: int in range(WATER_SEGMENTS):
		_add_up_triangle(surface, hub, ring[index], ring[(index + 1) % WATER_SEGMENTS])
	surface.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = "WaterSurface"
	instance.mesh = surface.commit()
	instance.material_override = _water_material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _add_river_surface() -> void:
	var points: PackedVector2Array = definition.river_points
	var sampled: Array[Vector2] = []
	for index: int in range(points.size() - 1):
		for step: int in range(RIVER_SUBDIVISIONS):
			var t: float = float(step) / float(RIVER_SUBDIVISIONS)
			sampled.append(points[index].lerp(points[index + 1], t))
	sampled.append(points[points.size() - 1])
	var half_width: float = definition.river_width * 0.5
	var y: float = definition.water_level + 0.01
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var left: Array[Vector3] = []
	var right: Array[Vector3] = []
	for index: int in range(sampled.size()):
		var before: Vector2 = sampled[maxi(index - 1, 0)]
		var after: Vector2 = sampled[mini(index + 1, sampled.size() - 1)]
		var tangent: Vector2 = after - before
		if tangent.length_squared() <= 0.0001:
			tangent = Vector2.RIGHT
		tangent = tangent.normalized()
		var perp := Vector2(-tangent.y, tangent.x)
		var point: Vector2 = sampled[index]
		var a: Vector2 = point + perp * half_width
		var b: Vector2 = point - perp * half_width
		left.append(Vector3(a.x, y, a.y))
		right.append(Vector3(b.x, y, b.y))
	for index: int in range(sampled.size() - 1):
		_add_up_triangle(surface, left[index], right[index], left[index + 1])
		_add_up_triangle(surface, right[index], right[index + 1], left[index + 1])
	surface.generate_normals()
	var instance := MeshInstance3D.new()
	instance.name = "RiverSurface"
	instance.mesh = surface.commit()
	instance.material_override = _water_material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _add_ford_markers() -> void:
	var container := Node3D.new()
	container.name = "FordMarkers"
	add_child(container)
	if definition.ford_points.is_empty():
		return
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = definition.ford_radius * 0.92
	disc_mesh.bottom_radius = definition.ford_radius * 0.92
	disc_mesh.height = 0.035
	disc_mesh.radial_segments = 16
	disc_mesh.rings = 0
	var pebble_material: StandardMaterial3D = _make_material(ROCK_COLOR.lightened(0.12), false)
	for index: int in range(definition.ford_points.size()):
		var ford: Vector2 = definition.ford_points[index]
		var patch := MeshInstance3D.new()
		patch.name = "Ford_%02d" % (index + 1)
		patch.mesh = disc_mesh
		patch.material_override = _ford_material
		patch.position = Vector3(ford.x, definition.water_level + 0.015, ford.y)
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(patch)
		for pebble_index: int in range(7):
			var angle: float = TAU * (float(pebble_index) + float(index) * 0.37) / 7.0
			var radius: float = definition.ford_radius * (0.72 + 0.05 * float(pebble_index % 3))
			var pebble_mesh := SphereMesh.new()
			pebble_mesh.radius = 0.13 + 0.04 * float(pebble_index % 2)
			pebble_mesh.height = pebble_mesh.radius * 1.1
			pebble_mesh.radial_segments = 5
			pebble_mesh.rings = 3
			var pebble := MeshInstance3D.new()
			pebble.name = "Pebble_%02d" % (pebble_index + 1)
			pebble.mesh = pebble_mesh
			pebble.material_override = pebble_material
			pebble.position = Vector3(
				ford.x + cos(angle) * radius,
				definition.water_level + 0.05,
				ford.y + sin(angle) * radius
			)
			pebble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			container.add_child(pebble)


## Adds a triangle with guaranteed upward-facing winding (+Y normal).
func _add_up_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ac := Vector2(c.x - a.x, c.z - a.z)
	if ac.y * ab.x - ac.x * ab.y < 0.0:
		surface.add_vertex(a)
		surface.add_vertex(c)
		surface.add_vertex(b)
		return
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)


# --- Props (kept as 18 named static bodies incl. TerrainBody) ---------------

func _build_props() -> void:
	_rock_material = _make_material(ROCK_COLOR, false)
	_trunk_material = _make_material(TRUNK_COLOR, false)
	_pine_dark_material = _make_material(PINE_DARK, false)
	_pine_light_material = _make_material(PINE_LIGHT, false)
	var rock_positions: Array[Vector2] = [
		Vector2(-2.5, 4.5), Vector2(5.8, -4.2), Vector2(11.5, 6.8),
		Vector2(-11.8, 8.5), Vector2(14.5, 0.5), Vector2(-4.8, -13.8),
	]
	var rock_sizes: Array[float] = [1.1, 0.85, 1.35, 1.0, 0.8, 0.95]
	var rock_yaws: Array[float] = [0.4, 1.3, 2.1, 0.9, 2.8, 1.7]
	for index: int in range(rock_positions.size()):
		var spot: Vector2 = _safe_prop_position(rock_positions[index], 1.3)
		_add_rock(index + 1, spot, rock_sizes[index], rock_yaws[index])
	var pine_positions: Array[Vector2] = [
		Vector2(-13.8, 2.2), Vector2(-16.0, 4.8), Vector2(-11.2, 4.9),
		Vector2(12.8, -8.0), Vector2(15.4, -5.2), Vector2(16.2, -10.1),
		Vector2(0.4, -12.8), Vector2(-2.2, -15.0), Vector2(3.2, 12.6),
		Vector2(6.4, 14.2), Vector2(10.4, 12.2),
	]
	var pine_sizes: Array[float] = [1.0, 1.15, 0.9, 1.05, 1.2, 0.95, 1.0, 1.1, 1.0, 1.1, 0.9]
	var pine_yaws: Array[float] = [0.2, 0.7, 0.4, 0.1, 0.5, 0.9, 0.3, 0.6, 0.15, 0.45, 0.8]
	for index: int in range(pine_positions.size()):
		var spot: Vector2 = _safe_prop_position(pine_positions[index], 1.4)
		_add_pine(index + 1, spot, pine_sizes[index], pine_yaws[index])
	_add_spawn_banner(_safe_prop_position(Vector2(-10.8, -4.4), 1.2))


## Moves a prop away from lake/river/fords/pass pinch when its preferred spot
## is wet on the active map definition; the original spot wins when dry.
func _safe_prop_position(preferred: Vector2, prop_radius: float) -> Vector2:
	if _prop_spot_ok(preferred):
		return preferred
	for ring: int in range(1, 25):
		var radius: float = 0.7 * float(ring)
		for step: int in range(16):
			var angle: float = TAU * float(step) / 16.0 + float(ring) * 0.31
			var candidate: Vector2 = preferred + Vector2(cos(angle), sin(angle)) * radius
			if _prop_spot_ok(candidate):
				return candidate
	return preferred


func _prop_spot_ok(point: Vector2) -> bool:
	if not definition.playable_bounds.grow(-PROP_SAFE_INSET).has_point(point):
		return false
	if TerrainShape.water_distance(definition, point.x, point.y) < PROP_WATER_CLEARANCE:
		return false
	if TerrainShape.is_water(definition, point.x, point.y, -0.25):
		return false
	if TerrainShape.is_ford(definition, point.x, point.y):
		return false
	if definition.river_points.size() >= 2:
		if TerrainShape.river_distance(definition, point.x, point.y) < definition.river_width * 0.5 + PROP_WATER_CLEARANCE:
			return false
	for pass_point: Vector2 in definition.pass_points:
		if point.distance_to(pass_point) < PROP_PASS_CLEARANCE:
			return false
	if definition.has_mountains() and TerrainShape.mountain_distance(definition, point.x, point.y) < 1.0:
		return false
	return true


func _add_rock(serial: int, map_position: Vector2, size: float, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.name = "Rock_%02d" % serial
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	body.position = _ground_point(map_position)
	body.rotation.y = yaw
	body.scale = Vector3(size * 1.1, size * 0.85, size)
	ValleyDressing.add_rock_cluster_visual(body, serial * 7 + 3)
	var shape := SphereShape3D.new()
	shape.radius = 0.72
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	collision.position = Vector3(0.0, 0.36, 0.0)
	body.add_child(collision)
	_navigation_region.add_child(body)


func _add_pine(serial: int, map_position: Vector2, size: float, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.name = "Pine_%02d" % serial
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	body.position = _ground_point(map_position)
	body.rotation.y = yaw
	body.scale = Vector3.ONE * size
	ValleyDressing.add_pine_visual(body)
	var shape := CylinderShape3D.new()
	shape.radius = 0.45
	shape.height = 2.4
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	collision.position = Vector3(0.0, 1.2, 0.0)
	body.add_child(collision)
	_navigation_region.add_child(body)


func _add_spawn_banner(map_position: Vector2) -> void:
	var root := Node3D.new()
	root.name = "SpawnBanner"
	root.position = _ground_point(map_position)
	root.rotation.y = deg_to_rad(-20.0)
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.05
	pole_mesh.bottom_radius = 0.08
	pole_mesh.height = 3.0
	pole_mesh.radial_segments = 6
	pole_mesh.rings = 0
	_attach_mesh(root, pole_mesh, _make_material(BANNER_GOLD, false), Vector3(0.0, 1.5, 0.0))
	var flag_mesh := BoxMesh.new()
	flag_mesh.size = Vector3(1.25, 0.62, 0.05)
	_attach_mesh(root, flag_mesh, _make_material(BANNER_BLUE, false), Vector3(0.68, 2.58, 0.0))
	var trim_mesh := BoxMesh.new()
	trim_mesh.size = Vector3(1.32, 0.07, 0.07)
	_attach_mesh(root, trim_mesh, _make_material(BANNER_GOLD, false), Vector3(0.68, 2.28, 0.0))
	var stripe_mesh := BoxMesh.new()
	stripe_mesh.size = Vector3(1.25, 0.1, 0.06)
	_attach_mesh(root, stripe_mesh, _make_material(BANNER_GOLD.darkened(0.15), false), Vector3(0.68, 2.86, 0.0))
	var finial_mesh := SphereMesh.new()
	finial_mesh.radius = 0.1
	finial_mesh.height = 0.2
	finial_mesh.radial_segments = 6
	finial_mesh.rings = 3
	_attach_mesh(root, finial_mesh, _make_material(BANNER_GOLD, false), Vector3(0.0, 3.1, 0.0))
	add_child(root)


func _attach_mesh(parent: Node3D, mesh: Mesh, material: Material, local_position: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	parent.add_child(instance)
	return instance


# --- Forests (presentation-only container) ---------------------------------

func _build_forests() -> void:
	var zones: Array[Dictionary] = get_forest_zones()
	if zones.is_empty():
		return
	var choppables: Array[Vector2] = []
	for entry: Dictionary in MapGenerator.build_resource_layout(definition):
		if (entry["kind"] as StringName) == &"tree":
			choppables.append(entry["pos"] as Vector2)
	var def_snapshot: MapDefinition = definition
	var water_check := func(x: float, z: float) -> bool:
		return _is_forest_forbidden(def_snapshot, x, z)
	if ResourceLoader.exists(FORESTS_SCRIPT_PATH):
		var forests_script: GDScript = load(FORESTS_SCRIPT_PATH) as GDScript
		if forests_script != null:
			forests_script.build(self, definition, zones, choppables, definition.terrain_seed, water_check)
			if get_node_or_null("Forests") is Node3D:
				return
	_build_fallback_forests(zones, choppables)


func _is_forest_forbidden(map_def: MapDefinition, x: float, z: float) -> bool:
	if map_def == null:
		return false
	var point := Vector2(x, z)
	if not map_def.playable_bounds.grow(-1.0).has_point(point):
		return true
	if TerrainShape.water_distance(map_def, x, z) < 0.7:
		return true
	if TerrainShape.is_ford(map_def, x, z):
		return true
	for ford: Vector2 in map_def.ford_points:
		if point.distance_to(ford) < map_def.ford_radius + 0.5:
			return true
	if map_def.river_points.size() >= 2:
		if TerrainShape.river_distance(map_def, x, z) < map_def.river_width * 0.5 + 0.6:
			return true
	for pass_point: Vector2 in map_def.pass_points:
		if point.distance_to(pass_point) < 1.6:
			return true
	if map_def.has_mountains() and TerrainShape.mountain_distance(map_def, x, z) < 0.8:
		return true
	return false


## Minimal non-colliding forest container used only when ValleyForests is absent.
func _build_fallback_forests(zones: Array[Dictionary], choppables: Array[Vector2]) -> void:
	var container := Node3D.new()
	container.name = "Forests"
	container.set_meta("presentation_only", true)
	add_child(container)
	var spawns: Array[Vector2] = [
		Vector2(definition.spawn_position.x, definition.spawn_position.z),
		Vector2(get_opposing_spawn_position().x, get_opposing_spawn_position().z),
	]
	var total_trees: int = 0
	for zone_index: int in range(zones.size()):
		var zone: Dictionary = zones[zone_index]
		var center: Vector2 = zone["center"]
		var zone_radius: float = float(zone["radius"])
		var species: Array = zone["species"]
		var zone_root := Node3D.new()
		zone_root.name = "Forest_%d" % zone_index
		zone_root.set_meta("zone_index", zone_index)
		zone_root.set_meta("center", center)
		zone_root.set_meta("radius", zone_radius)
		container.add_child(zone_root)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("bannerfall.forest_fallback.%d.%d" % [definition.terrain_seed, zone_index])
		var target_count: int = rng.randi_range(FALLBACK_FOREST_MIN_TREES, FALLBACK_FOREST_MAX_TREES)
		var placed: Array[Vector2] = []
		var planted: int = 0
		for _attempt: int in range(600):
			if planted >= target_count:
				break
			var angle: float = rng.randf_range(0.0, TAU)
			var distance: float = sqrt(rng.randf()) * maxf(zone_radius - 0.7, 0.5)
			var spot: Vector2 = center + Vector2(cos(angle), sin(angle)) * distance
			if _is_forest_forbidden(definition, spot.x, spot.y):
				continue
			var blocked: bool = false
			for chop: Vector2 in choppables:
				if spot.distance_to(chop) < 1.5:
					blocked = true
					break
			if not blocked:
				for spawn: Vector2 in spawns:
					if spot.distance_to(spawn) < 4.0:
						blocked = true
						break
			if not blocked:
				for other: Vector2 in placed:
					if spot.distance_to(other) < 1.9:
						blocked = true
						break
			if blocked:
				continue
			placed.append(spot)
			var species_name: StringName = &"pine"
			if not species.is_empty():
				species_name = StringName(species[planted % species.size()])
			var tree := Node3D.new()
			tree.name = "ForestTree_%02d" % (planted + 1)
			tree.position = _ground_point(spot)
			tree.rotation.y = rng.randf_range(0.0, TAU)
			var scale_factor: float = rng.randf_range(0.85, 1.15)
			tree.scale = Vector3.ONE * scale_factor
			var model: Node3D = PlaceholderModelFactory.build_model(StringName("resource.tree_%s" % String(species_name)))
			if model == null:
				model = PlaceholderModelFactory.build_model(&"resource.tree")
			if model == null:
				model = _make_fallback_tree_visual(species_name)
			tree.add_child(model)
			zone_root.add_child(tree)
			planted += 1
			total_trees += 1
		zone_root.set_meta("decorative_tree_count", planted)
	container.set_meta("zone_count", zones.size())
	container.set_meta("tree_count", total_trees)


func _make_fallback_tree_visual(species: StringName) -> Node3D:
	var root := Node3D.new()
	var crown_color: Color = PINE_DARK
	if species == &"oak":
		crown_color = Color("#4d7a38")
	elif species == &"birch":
		crown_color = Color("#8ba64d")
	elif species == &"maple":
		crown_color = Color("#b65f32")
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.16
	trunk_mesh.bottom_radius = 0.24
	trunk_mesh.height = 2.4
	trunk_mesh.radial_segments = 6
	trunk_mesh.rings = 0
	var trunk := _attach_mesh(root, trunk_mesh, _make_material(TRUNK_COLOR, false), Vector3(0.0, 1.2, 0.0))
	trunk.name = "Trunk"
	if species == &"pine":
		for level: int in range(3):
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 1.15 - float(level) * 0.26
			cone.height = 1.7
			cone.radial_segments = 7
			cone.rings = 0
			var cone_node := _attach_mesh(
				root, cone, _make_material(crown_color.lightened(float(level) * 0.08), false),
				Vector3(0.0, 2.6 + float(level) * 1.0, 0.0)
			)
			cone_node.name = "Canopy_%d" % (level + 1)
	else:
		var crown := SphereMesh.new()
		crown.radius = 1.45 if species == &"oak" else 1.1
		crown.height = crown.radius * 1.7
		crown.radial_segments = 7
		crown.rings = 4
		var crown_node := _attach_mesh(root, crown, _make_material(crown_color, false), Vector3(0.0, 3.1, 0.0))
		crown_node.name = "Canopy"
	return root


# --- Ridge rocks & navigation ----------------------------------------------

func _build_ridge_dressing() -> void:
	if definition.ridge_centers.is_empty():
		return
	var root := Node3D.new()
	root.name = "RidgeRocks"
	add_child(root)
	var material: StandardMaterial3D = _make_material(ROCK_COLOR.darkened(0.05), false)
	var serial: int = 0
	for ridge_index: int in range(definition.ridge_centers.size()):
		var ridge: Vector2 = definition.ridge_centers[ridge_index]
		var away := Vector2.RIGHT
		if not definition.pass_points.is_empty():
			var nearest_pass: Vector2 = definition.pass_points[ridge_index % definition.pass_points.size()]
			var delta: Vector2 = ridge - nearest_pass
			if delta.length_squared() > 0.01:
				away = delta.normalized()
		var perp := Vector2(-away.y, away.x)
		for cluster: int in range(2):
			for chunk: int in range(3):
				serial += 1
				var lateral: float = (float(chunk) - 1.0) * 0.75 + float(cluster) * 0.3
				var offset: Vector2 = away * (0.35 + float(cluster) * 0.55) + perp * lateral
				var spot: Vector2 = ridge + offset * definition.ridge_radius * 0.55
				var rock_mesh := SphereMesh.new()
				rock_mesh.radius = 0.5 + 0.14 * float(chunk % 2) + 0.1 * float(cluster)
				rock_mesh.height = rock_mesh.radius * 1.25
				rock_mesh.radial_segments = 5
				rock_mesh.rings = 3
				var node := MeshInstance3D.new()
				node.name = "RidgeRock_%02d" % serial
				node.mesh = rock_mesh
				node.material_override = material
				node.position = _ground_point(spot) + Vector3(0.0, rock_mesh.radius * 0.35, 0.0)
				node.rotation.y = float(serial) * 0.73
				node.scale = Vector3(1.2, 0.85, 1.0)
				root.add_child(node)


func _bake_navigation() -> void:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = definition.nav_agent_radius
	nav_mesh.agent_height = definition.nav_agent_height
	nav_mesh.agent_max_climb = definition.nav_agent_max_climb
	nav_mesh.agent_max_slope = definition.nav_agent_max_slope
	nav_mesh.cell_size = definition.nav_cell_size
	nav_mesh.cell_height = definition.nav_cell_height
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nav_mesh.geometry_collision_mask = CollisionLayers.NAVIGATION_SOURCE_MASK
	_navigation_region.navigation_mesh = nav_mesh
	_navigation_region.bake_navigation_mesh(false)
	# Mountains are blocked by TerrainShape predicates (not only by steep
	# slopes); drop nav polygons whose centroid sits inside an impassable core.
	if definition.has_mountains():
		ValleyMountains.strip_blocked_navigation(nav_mesh, definition)
	if nav_mesh.get_polygon_count() == 0:
		push_error("Navigation bake produced no polygons. Check map colliders and navigation masks.")


func _ground_point(map_position: Vector2) -> Vector3:
	return Vector3(
		map_position.x,
		TerrainShape.height_at(definition, map_position.x, map_position.y),
		map_position.y
	)


# --- Terrain palette helpers ------------------------------------------------

func _terrain_color(cx: float, cz: float, h00: float, h10: float, h01: float, h11: float) -> Color:
	var average_height: float = (h00 + h10 + h01 + h11) * 0.25
	var height_ratio: float = clampf(
		(average_height + definition.terrain_hill_height) / maxf(definition.terrain_hill_height * 2.0, 0.01),
		0.0,
		1.0
	)
	var phase: float = float(definition.terrain_seed) * 0.013
	var patch_a: float = 0.5 + 0.5 * sin(cx * 0.31 + phase) * cos(cz * 0.39 - phase * 0.7)
	var patch_b: float = 0.5 + 0.5 * sin((cx + cz) * 0.57 + phase * 1.9)
	var patch_c: float = _value_noise(cx * 0.42, cz * 0.42, phase)
	var patch: float = clampf(patch_a * 0.45 + patch_b * 0.3 + patch_c * 0.35, 0.0, 1.0)
	var grass: Color = GRASS_LOW.lerp(GRASS_MID, patch)
	grass = grass.lerp(GRASS_LUSH, clampf((patch_c - 0.45) * 1.4, 0.0, 1.0) * 0.65)
	grass = grass.lerp(GRASS_DRY, clampf((height_ratio - 0.52) * 1.5 + (patch_b - 0.5) * 0.35, 0.0, 1.0) * 0.7)
	grass = grass.lightened((patch_c - 0.5) * 0.09)
	var trail_d: float = _trail_distance(cx, cz)
	var trail: float = 1.0 - smoothstep(0.42, 1.5 + 0.45 * patch_b, trail_d)
	grass = grass.lerp(EARTH_TRAIL.lerp(EARTH, patch_c), trail * 0.6)
	var spawn_offset := Vector2(cx - definition.spawn_position.x, cz - definition.spawn_position.z)
	var clearing: float = 1.0 - smoothstep(SPAWN_CLEARING_RADIUS - 1.3, SPAWN_CLEARING_RADIUS + 0.3, spawn_offset.length())
	var opposing: Vector2 = _opposing_xz()
	var enemy_offset := Vector2(cx - opposing.x, cz - opposing.y)
	var enemy_clearing: float = 1.0 - smoothstep(1.7, 3.5, enemy_offset.length())
	var earth: Color = EARTH.lerp(GRASS_DRY, 0.18 * patch_b)
	grass = grass.lerp(earth, clampf(clearing * 0.85 + enemy_clearing * 0.62, 0.0, 0.9))
	# Sandy shoreline and wet river banks frame the water bodies.
	if definition.water_radius > 0.0:
		var lake_d: float = TerrainShape.water_distance(definition, cx, cz)
		var shore: float = 1.0 - smoothstep(0.2, 1.4, absf(lake_d))
		grass = grass.lerp(EARTH_TRAIL.lightened(0.12), shore * 0.55)
	if definition.river_points.size() >= 2:
		var river_d: float = TerrainShape.river_distance(definition, cx, cz)
		var bank: float = 1.0 - smoothstep(definition.river_width * 0.5 - 0.2, definition.river_width * 0.5 + 1.2, river_d)
		grass = grass.lerp(EARTH_TRAIL.darkened(0.05), bank * 0.5)
	var submerged: float = clampf(
		(definition.water_level - average_height) / maxf(definition.water_depth, 0.05),
		0.0,
		1.0
	)
	if definition.has_water() and submerged > 0.0:
		grass = grass.lerp(Color("#3c5c56"), submerged * 0.6)
	if definition.has_terrain_features():
		grass = ValleyMountains.blend_terrain_color(definition, cx, cz, grass, average_height)
	return grass


func _opposing_xz() -> Vector2:
	if definition.opposing_spawn != Vector3.ZERO:
		return Vector2(definition.opposing_spawn.x, definition.opposing_spawn.z)
	var center: Vector2 = definition.playable_bounds.position + definition.playable_bounds.size * 0.5
	var spawn := Vector2(definition.spawn_position.x, definition.spawn_position.z)
	var toward: Vector2 = center - spawn
	var direction: Vector2 = toward.normalized() if toward.length_squared() > 0.0001 else Vector2.RIGHT
	return center + direction * LEGACY_OPPOSING_DISTANCE_FROM_CENTER


func _face_color(base: Color, a: Vector3, b: Vector3, c: Vector3, ix: int, iz: int, triangle: int) -> Color:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	var slope: float = clampf(1.0 - normal.y, 0.0, 1.0)
	var color: Color = base
	if slope > 0.02:
		var rock_tint: Color = ROCK_TINT
		if definition.has_terrain_features():
			var mid := Vector3((a.x + b.x + c.x) / 3.0, 0.0, (a.z + b.z + c.z) / 3.0)
			rock_tint = ValleyMountains.slope_tint_color(definition, mid.x, mid.z, ROCK_TINT)
		color = color.lerp(rock_tint, clampf((slope - 0.02) * 4.2, 0.0, 0.6))
	var hash_value: float = _hash01(float(ix) * 12.9898 + float(iz) * 78.233 + float(definition.terrain_seed) * 0.017 + float(triangle) * 3.71)
	var brightness: float = 1.0 + (hash_value - 0.5) * 0.15
	if triangle == 1:
		brightness *= 0.965
	var warm: float = (hash_value - 0.5) * 0.05
	return Color(
		clampf(color.r * brightness + warm * 0.6, 0.0, 1.0),
		clampf(color.g * brightness, 0.0, 1.0),
		clampf(color.b * brightness - warm * 0.4, 0.0, 1.0),
		color.a
	)


func _trail_distance(x: float, z: float) -> float:
	var point := Vector2(x, z)
	var best: float = INF
	for i: int in range(TRAIL_POINTS.size() - 1):
		var a: Vector2 = TRAIL_POINTS[i]
		var b: Vector2 = TRAIL_POINTS[i + 1]
		var ab: Vector2 = b - a
		var t: float = clampf((point - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, point.distance_to(a + ab * t))
	return best


func _value_noise(x: float, z: float, phase: float) -> float:
	var ix: float = floorf(x)
	var iz: float = floorf(z)
	var fx: float = x - ix
	var fz: float = z - iz
	var sx: float = fx * fx * (3.0 - 2.0 * fx)
	var sz: float = fz * fz * (3.0 - 2.0 * fz)
	var n00: float = _hash01(ix * 37.1 + iz * 91.7 + phase)
	var n10: float = _hash01((ix + 1.0) * 37.1 + iz * 91.7 + phase)
	var n01: float = _hash01(ix * 37.1 + (iz + 1.0) * 91.7 + phase)
	var n11: float = _hash01((ix + 1.0) * 37.1 + (iz + 1.0) * 91.7 + phase)
	return lerpf(lerpf(n00, n10, sx), lerpf(n01, n11, sx), sz)


func _hash01(value: float) -> float:
	return fposmod(sin(value) * 43758.5453, 1.0)


func _add_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	surface.set_color(color.srgb_to_linear())
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)


func _make_material(color: Color, use_vertex_color: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.vertex_color_use_as_albedo = use_vertex_color
	material.roughness = 0.95
	material.metallic = 0.0
	return material
