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
const TERRAIN_PRESENTATION_SCRIPT_PATH: String = "res://scripts/presentation/environment/procedural_terrain_controller.gd"
const TERRAIN_PRESENTATION_NODE: String = "ProceduralTerrain"
const LEGACY_WATER_NODES: Array[String] = ["WaterSurface", "RiverSurface", "FordMarkers", "RidgeRocks"]
const FALLBACK_FOREST_MIN_TREES: int = 10
const FALLBACK_FOREST_MAX_TREES: int = 16

@export var definition: MapDefinition
## When true the next _ready() skips the synchronous build because the owning
## match scene replaces the authored definition and drives a staged rebuild.
var defer_initial_build: bool = false

var _navigation_region: NavigationRegion3D
var _terrain_body: StaticBody3D
var _terrain_material: StandardMaterial3D
var _rock_material: StandardMaterial3D
var _trunk_material: StandardMaterial3D
var _pine_dark_material: StandardMaterial3D
var _pine_light_material: StandardMaterial3D
var _water_material: StandardMaterial3D
var _ford_material: StandardMaterial3D
var _active_cache_key: int = 0


func _ready() -> void:
	_navigation_region = $NavigationRegion3D as NavigationRegion3D
	if defer_initial_build:
		defer_initial_build = false
		return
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
	rebuild_for_definition_with_key(new_definition, MapPreparedCache.key_for(new_definition))


## Same as [method rebuild_for_definition] but reuses a precomputed
## [method MapPreparedCache.key_for] key from staged hosts (avoids re-hashing
## the definition fingerprint on the build frame).
func rebuild_for_definition_with_key(new_definition: MapDefinition, cache_key: int) -> void:
	if new_definition == null:
		push_error("TestValleyMap.rebuild_for_definition requires a MapDefinition.")
		return
	definition = new_definition
	if _navigation_region == null:
		_navigation_region = get_node_or_null("NavigationRegion3D") as NavigationRegion3D
	_rebuild_all(cache_key if cache_key != 0 else MapPreparedCache.key_for(definition))
	map_ready.emit()


## Most recently resolved prepared-cache key for this map (0 before any build).
func get_prepared_cache_key() -> int:
	return _active_cache_key


## Cooperative rebuild behind the loading overlay: same build/cache path as
## [method rebuild_for_definition] with one-frame yields between stages.
func rebuild_for_definition_stepped(new_definition: MapDefinition, report: Callable = Callable()) -> void:
	if new_definition == null:
		push_error("TestValleyMap.rebuild_for_definition requires a MapDefinition.")
		return
	definition = new_definition
	if _navigation_region == null:
		_navigation_region = get_node_or_null("NavigationRegion3D") as NavigationRegion3D
	var cache_key: int = MapPreparedCache.key_for(definition)
	_active_cache_key = cache_key
	var cached_scene: PackedScene = MapPreparedCache.get_scene(cache_key)
	_report_build_step(report, 0.04, "Checking prepared battlefields")
	await _yield_build_frame()
	if cached_scene != null:
		_clear_generated()
		if _restore_from_prepared(cached_scene):
			_apply_cached_ground()
			_attach_terrain_presentation()
			_report_build_step(report, 1.0, "Battlefield ready")
			map_ready.emit()
			return
		MapPreparedCache.remove(cache_key)
		_clear_generated()
	_clear_generated()
	_terrain_material = _make_material(Color.WHITE, true)
	var steps: Array[Callable] = [Callable(self, "_build_water"), Callable(self, "_build_props"), Callable(self, "_build_forests"), Callable(self, "_build_ridge_dressing"), Callable(self, "_build_mountains_step"), Callable(self, "_build_backdrop_step"), Callable(self, "_build_dressing_step"), Callable(self, "_build_water_polish")]
	var labels: Array[String] = ["Filling rivers and fords", "Scattering rocks and timber", "Planting forests", "Sculpting ridges", "Raising mountains", "Painting the horizon", "Dressing the valley", "Polishing water"]
	var total_steps: int = steps.size() + 4
	_report_build_step(report, 1.0 / float(total_steps), "Raising terrain…")
	await _yield_build_frame()
	await _build_terrain_async()
	for index: int in range(steps.size()):
		_report_build_step(report, float(index + 2) / float(total_steps), "%s…" % labels[index])
		await _yield_build_frame()
		var step: Callable = steps[index]
		if step.is_valid():
			step.call()
	_report_build_step(report, float(steps.size() + 2) / float(total_steps), "Charting paths…")
	await _yield_build_frame()
	await _bake_navigation_async()
	_report_build_step(report, float(steps.size() + 3) / float(total_steps), "Tinting the ground…")
	await _yield_build_frame()
	_apply_biome_ground()
	_report_build_step(report, 1.0, "Caching the battlefield…")
	await _yield_build_frame()
	_store_prepared_step()
	_attach_terrain_presentation()
	_report_build_step(report, 1.0, "Battlefield ready")
	map_ready.emit()


func _yield_build_frame() -> void:
	if is_inside_tree():
		await get_tree().process_frame

func _build_mountains_step() -> void:
	ValleyMountains.build(self, definition)

func _build_backdrop_step() -> void:
	# Resource-bearing trees are spawned as harvestable ResourceNodeEntity
	# actors; backdrop treeline/forest walls are intentionally omitted so no
	# non-resource tree silhouettes appear on the battlefield.
	ValleyBackdrop.build(definition, self, false)

func _build_dressing_step() -> void:
	_ensure_clean_layer("Dressing")

func _store_prepared_step() -> void:
	MapPreparedCache.prewarm(_active_cache_key if _active_cache_key != 0 else MapPreparedCache.key_for(definition), self)

func _report_build_step(report: Callable, fraction: float, label: String) -> void:
	if report.is_valid():
		report.call(clampf(fraction, 0.0, 1.0), label)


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


func _rebuild_all(cache_key: int = 0) -> void:
	if not _validate_definition():
		return
	if cache_key == 0:
		cache_key = MapPreparedCache.key_for(definition)
	_active_cache_key = cache_key
	var cached_scene: PackedScene = MapPreparedCache.get_scene(cache_key)
	if cached_scene != null:
		_clear_generated()
		if _restore_from_prepared(cached_scene):
			_apply_cached_ground()
			_attach_terrain_presentation()
			return
		MapPreparedCache.remove(cache_key)
	_clear_generated()
	_terrain_material = _make_material(Color.WHITE, true)
	_build_terrain()
	_build_water()
	_build_props()
	_build_forests()
	_build_ridge_dressing()
	ValleyMountains.build(self, definition)
	ValleyBackdrop.build(definition, self, false)
	_ensure_clean_layer("Dressing")
	_build_water_polish()
	_bake_navigation()
	_apply_biome_ground()
	MapPreparedCache.prewarm(cache_key, self)
	_attach_terrain_presentation()


func _restore_from_prepared(scene: PackedScene) -> bool:
	var template: Node = scene.instantiate()
	if template == null:
		return false
	var tpl_nav: NavigationRegion3D = template.get_node_or_null("NavigationRegion3D") as NavigationRegion3D
	if tpl_nav == null:
		template.free()
		return false
	for child: Node in template.get_children():
		if child == tpl_nav:
			continue
		template.remove_child(child)
		_clear_node_owner(child)
		add_child(child)
	if _navigation_region == null:
		_navigation_region = get_node_or_null("NavigationRegion3D") as NavigationRegion3D
	if _navigation_region == null:
		template.free()
		return false
	for child: Node in tpl_nav.get_children():
		tpl_nav.remove_child(child)
		_clear_node_owner(child)
		_navigation_region.add_child(child)
	_navigation_region.navigation_mesh = tpl_nav.navigation_mesh
	_terrain_body = _navigation_region.get_node_or_null("TerrainBody") as StaticBody3D
	template.free()
	_localize_cached_materials()
	return _terrain_body != null


func _clear_node_owner(node: Node) -> void:
	node.owner = null
	for child: Node in node.get_children():
		_clear_node_owner(child)


func _localize_cached_materials() -> void:
	var duplicated: Dictionary = {}
	for node_name: String in ["WaterSurface", "RiverSurface"]:
		var water_mesh: MeshInstance3D = get_node_or_null(node_name) as MeshInstance3D
		if water_mesh == null or not (water_mesh.material_override is StandardMaterial3D):
			continue
		var water_source: StandardMaterial3D = water_mesh.material_override as StandardMaterial3D
		var water_id: int = water_source.get_instance_id()
		var water_copy: Material = duplicated.get(water_id, null) as Material
		if water_copy == null:
			water_copy = water_source.duplicate() as StandardMaterial3D
			duplicated[water_id] = water_copy
		water_mesh.material_override = water_copy
	var backdrop: Node3D = get_node_or_null("Backdrop") as Node3D
	if backdrop == null:
		return
	for node: Node in backdrop.find_children("*", "MeshInstance3D", true, false):
		var mesh_node: MeshInstance3D = node as MeshInstance3D
		if mesh_node == null or not (mesh_node.material_override is StandardMaterial3D):
			continue
		var source: StandardMaterial3D = mesh_node.material_override as StandardMaterial3D
		var source_id: int = source.get_instance_id()
		var target: Material = duplicated.get(source_id, null) as Material
		if target == null:
			var copy: StandardMaterial3D = source.duplicate() as StandardMaterial3D
			if source.has_meta(&"biome_orig_backdrop_albedo"):
				copy.set_meta(&"biome_orig_backdrop_albedo", source.get_meta(&"biome_orig_backdrop_albedo"))
			duplicated[source_id] = copy
			target = copy
		mesh_node.material_override = target

func _apply_cached_ground() -> void:
	if not ResourceLoader.exists(GROUND_SCRIPT_PATH):
		return
	var ground_script: GDScript = load(GROUND_SCRIPT_PATH) as GDScript
	if ground_script == null:
		return
	if ground_script.has_method("apply_cached_presentation"):
		ground_script.call("apply_cached_presentation", self, definition)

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

## Additive presentation hook after terrain/biome build: procedural grass/rock
## ground cover and building ground patches (visual only, not cached, no
## gameplay/navigation change).
func _attach_terrain_presentation() -> void:
	if definition == null or not ResourceLoader.exists(TERRAIN_PRESENTATION_SCRIPT_PATH):
		return
	var existing: Node = get_node_or_null(NodePath(TERRAIN_PRESENTATION_NODE))
	if existing != null:
		remove_child(existing)
		existing.free()
	var script: GDScript = load(TERRAIN_PRESENTATION_SCRIPT_PATH) as GDScript
	if script == null:
		return
	var controller: Node = script.new() as Node
	if controller == null:
		return
	controller.name = TERRAIN_PRESENTATION_NODE
	add_child(controller)
	if controller.has_method("configure"):
		controller.call("configure", self, definition)
	# The controller owns the static resource-model MultiMesh batcher
	# (EnvironmentResourceBatcher) and reconciles it against SkirmishWorld.

# --- Terrain ----------------------------------------------------------------

func _build_terrain() -> void:
	# Feature maps build a finer visual grid so cliff skirts read as sharp
	# low-poly rock; legacy maps keep the authored subdivision count unchanged.
	var terrain_mesh: ArrayMesh = ValleyTerrainMesh.build_visual_mesh(definition)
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
	var collision_shape := ConcavePolygonShape3D.new()
	collision_shape.set_faces(ValleyTerrainMesh.build_collision_faces(definition, COLLISION_SUBDIVISION))
	collision.shape = collision_shape
	_terrain_body.add_child(collision)
	_navigation_region.add_child(_terrain_body)

func _build_terrain_async() -> void:
	_terrain_body = await ValleyTerrainMesh.build_terrain_staged(
		self, definition, _terrain_material, _navigation_region, COLLISION_SUBDIVISION
	)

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
	for index: int in range(definition.ford_points.size()):
		var ford: Vector2 = definition.ford_points[index]
		var patch := MeshInstance3D.new()
		patch.name = "Ford_%02d" % (index + 1)
		patch.mesh = disc_mesh
		patch.material_override = _ford_material
		patch.position = Vector3(ford.x, definition.water_level + 0.015, ford.y)
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(patch)
	# Small ford pebbles were removed as non-gameplay ground clutter; the ford
	# patch disc carries the gameplay-readable shallow crossing cue.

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
	# Only harvestable resource nodes may look like trees/rocks on the map.
	# Decorative non-resource pines and boulders are intentionally omitted.
	var prop_scale := Vector2(
		maxf(definition.playable_bounds.size.x / 72.0, 1.0),
		maxf(definition.playable_bounds.size.y / 66.0, 1.0)
	)
	_add_spawn_banner(_safe_prop_position(Vector2(-10.8, -4.4) * prop_scale, 1.2))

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
	StaticModelBatcher.merge_model(root, "map|spawn_banner")

func _attach_mesh(parent: Node3D, mesh: Mesh, material: Material, local_position: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	parent.add_child(instance)
	return instance

# --- Forests (presentation-only container) ---------------------------------

func _build_forests() -> void:
	# No decorative forest trees: every standing tree on the battlefield is a
	# choppable ResourceNodeEntity spawned by SkirmishWorld. Keep an empty
	# container so external layer lookups stay stable.
	_ensure_clean_layer("Forests")

func _ensure_clean_layer(layer_name: String) -> Node3D:
	var existing: Node = get_node_or_null(layer_name)
	if existing is Node3D and existing != null:
		for child: Node in existing.get_children():
			existing.remove_child(child)
			child.free()
		return existing as Node3D
	if existing != null:
		remove_child(existing)
		existing.free()
	var layer := Node3D.new()
	layer.name = layer_name
	layer.set_meta("presentation_only", true)
	add_child(layer)
	return layer

func _is_forest_forbidden(map_def: MapDefinition, x: float, z: float) -> bool:
	if map_def == null:
		return false
	var point := Vector2(x, z)
	if not map_def.playable_bounds.grow(-1.0).has_point(point):
		return true
	var near_still: bool = false
	if map_def.water_radius > 0.0:
		var reach: float = map_def.water_radius * 1.11 + 0.7
		if absf(x - map_def.water_center.x) <= reach and absf(z - map_def.water_center.y) <= reach:
			near_still = true
	if not near_still and map_def.has_ponds():
		for index: int in range(mini(map_def.extra_water_centers.size(), map_def.extra_water_radii.size())):
			var center: Vector2 = map_def.extra_water_centers[index]
			var reach: float = map_def.extra_water_radii[index] * 1.11 + 0.7
			if absf(x - center.x) <= reach and absf(z - center.y) <= reach:
				near_still = true
				break
	if not near_still and map_def.has_ocean():
		near_still = true
	if near_still and TerrainShape.water_distance(map_def, x, z) < 0.7:
		return true
	for ford: Vector2 in map_def.ford_points:
		if point.distance_to(ford) < map_def.ford_radius + 0.5:
			return true
	if map_def.river_points.size() >= 2:
		var river_extent: float = map_def.river_width * 0.5 + 0.6
		var pts: PackedVector2Array = map_def.river_points
		var min_x: float = pts[0].x
		var max_x: float = min_x
		var min_z: float = pts[0].y
		var max_z: float = min_z
		for index: int in range(1, pts.size()):
			min_x = minf(min_x, pts[index].x)
			max_x = maxf(max_x, pts[index].x)
			min_z = minf(min_z, pts[index].y)
			max_z = maxf(max_z, pts[index].y)
		if x >= min_x - river_extent and x <= max_x + river_extent and z >= min_z - river_extent and z <= max_z + river_extent:
			if TerrainShape.river_distance(map_def, x, z) < river_extent:
				return true
	for pass_point: Vector2 in map_def.pass_points:
		if point.distance_to(pass_point) < 1.6:
			return true
	if map_def.has_mountains():
		var near_mountain: bool = false
		var count: int = TerrainShape.mountain_count(map_def)
		for index: int in range(count):
			var center: Vector2 = map_def.mountain_centers[index]
			var reach: float = map_def.mountain_radii[index] * 1.11 + 0.82
			if absf(x - center.x) <= reach and absf(z - center.y) <= reach:
				near_mountain = true
				break
		if near_mountain and TerrainShape.mountain_distance(map_def, x, z) < 0.8:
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
	# Ridge dressing rocks are non-harvestable and were removed with the other
	# resource-lookalike props; ridges stay as pure terrain silhouettes.
	if definition.ridge_centers.is_empty():
		return
	_ensure_clean_layer("RidgeRocks")

func _new_navigation_mesh() -> NavigationMesh:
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
	return nav_mesh

func _finalize_navigation_mesh(nav_mesh: NavigationMesh) -> void:
	# Mountains are blocked by TerrainShape predicates (not only by steep
	# slopes); drop nav polygons whose centroid sits inside an impassable core.
	if definition.has_mountains():
		ValleyMountains.strip_blocked_navigation(nav_mesh, definition)
	if nav_mesh.get_polygon_count() == 0:
		push_error("Navigation bake produced no polygons. Check map colliders and navigation masks.")

func _bake_navigation() -> void:
	var nav_mesh: NavigationMesh = _new_navigation_mesh()
	_navigation_region.navigation_mesh = nav_mesh
	_navigation_region.bake_navigation_mesh(false)
	_finalize_navigation_mesh(nav_mesh)

## Cooperative threaded navigation bake for staged loading: Godot bakes the nav
## mesh on a NavigationServer worker thread while loading frames keep painting.
func _bake_navigation_async() -> void:
	if not is_inside_tree():
		_bake_navigation()
		return
	var nav_mesh: NavigationMesh = _new_navigation_mesh()
	_navigation_region.navigation_mesh = nav_mesh
	var done: Array[bool] = [false]
	var on_done: Callable = func() -> void: done[0] = true
	_navigation_region.bake_finished.connect(on_done, CONNECT_ONE_SHOT)
	_navigation_region.bake_navigation_mesh(true)
	while not done[0]:
		if not is_inside_tree():
			if _navigation_region.bake_finished.is_connected(on_done):
				_navigation_region.bake_finished.disconnect(on_done)
			return
		await get_tree().process_frame
	_finalize_navigation_mesh(nav_mesh)

func _ground_point(map_position: Vector2) -> Vector3:
	return Vector3(
		map_position.x,
		TerrainShape.height_at(definition, map_position.x, map_position.y),
		map_position.y
	)
func _make_material(color: Color, use_vertex_color: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.vertex_color_use_as_albedo = use_vertex_color
	material.roughness = 0.95
	material.metallic = 0.0
	return material
