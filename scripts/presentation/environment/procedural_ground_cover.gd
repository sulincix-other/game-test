class_name ProceduralGroundCover
extends Node3D
## Deterministic MultiMesh grass tufts and pebbles / small rocks (visual only).
## Two MultiMeshInstance3D nodes (2 draw calls, no shadows) use shared meshes,
## materials and per-instance transform/color. Placement rejects water, fords,
## trails, spawn clearings, mountains, steep slopes, passes and resource nodes.
## Building placement hides overlapping instances through a spatial grid and
## restores them when buildings die; no per-frame CPU loop runs here.

const CELL_SIZE: float = 4.0
const MASK_GROW: float = 0.14
const BOUNDS_INSET: float = 1.4
const TRAIL_CLEAR_GRASS: float = 1.55
const TRAIL_CLEAR_ROCK: float = 1.45
const SPAWN_CLEARANCE: float = 4.9
const PAINT_RNG_SALT: String = "bannerfall.ground_cover"
const GRASS_CAP: Array[int] = [1100, 3600, 6000]
const GRASS_DENSITY: Array[float] = [0.055, 0.20, 0.32]
const ROCK_CAP: Array[int] = [600, 1500, 2600]
const ROCK_DENSITY: Array[float] = [0.032, 0.085, 0.14]

static var _zero_xform: Transform3D = Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

var _grass_mm: MultiMesh = null
var _rock_mm: MultiMesh = null
var _grass_xforms: Array[Transform3D] = []
var _rock_xforms: Array[Transform3D] = []
var _grass_positions: PackedVector2Array = PackedVector2Array()
var _rock_positions: PackedVector2Array = PackedVector2Array()
var _grass_grid: Dictionary = {}
var _rock_grid: Dictionary = {}
var _hidden_grass: Dictionary = {}
var _hidden_rock: Dictionary = {}
var _built: bool = false
var _quality: int = 1
var _biome: StringName = &"meadow"
var _grass_total: int = 0
var _rock_total: int = 0
var _grass_attempts: int = 0
var _rock_attempts: int = 0
var _probe_y: float = 0.0


## Builds the ground cover for [param map] / [param definition]. [param quality]
## < 0 reads GameSettings; [param map] supplies the generated resource layout.
func build(map: Node3D, definition: MapDefinition, quality: int = -1) -> void:
	_clear()
	if definition == null:
		return
	_quality = GraphicsSettingsApplier.resolve_quality(quality)
	_biome = ValleyGround.resolve_biome(definition)
	_built = true
	set_meta(&"built", true)
	set_meta(&"quality", _quality)
	set_meta(&"biome", _biome)
	if GraphicsSettingsApplier.is_headless():
		set_meta(&"grass_count", 0)
		set_meta(&"rock_count", 0)
		return
	var area: float = maxf(definition.playable_bounds.size.x * definition.playable_bounds.size.y, 1.0)
	var biome_grass: float = 0.0
	if _biome != &"desert":
		biome_grass = 0.38 if _biome == &"swamp" else 1.0
	var grass_target: int = clampi(int(round(area * float(GRASS_DENSITY[_quality]) * biome_grass)), 0, int(GRASS_CAP[_quality]))
	var rock_target: int = clampi(int(round(area * float(ROCK_DENSITY[_quality]))), 0, int(ROCK_CAP[_quality]))
	if biome_grass <= 0.0:
		grass_target = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s.%d.%s" % [PAINT_RNG_SALT, definition.terrain_seed, String(_biome)])
	var resources: Dictionary = _resource_grid(map, definition)
	if grass_target > 0:
		_build_grass(definition, grass_target, rng, resources)
	if rock_target > 0:
		_build_rocks(definition, rock_target, rng, resources)
	_grass_total = _grass_positions.size()
	_rock_total = _rock_positions.size()
	set_meta(&"grass_count", _grass_total)
	set_meta(&"rock_count", _rock_total)


## Hides grass/rocks overlapped by building ground patches. Each descriptor is
## {"id", "x", "z", "yaw", "hx", "hz"} where hx/hz are patch ellipse extents.
func sync_building_masks(buildings: Array[Dictionary]) -> void:
	if _grass_mm == null and _rock_mm == null:
		return
	var next_grass: Dictionary = _hidden_for(_grass_grid, _grass_positions, buildings, 1.0)
	var next_rock: Dictionary = _hidden_for(_rock_grid, _rock_positions, buildings, 0.94)
	_apply_hidden(_grass_mm, _grass_xforms, _hidden_grass, next_grass)
	_apply_hidden(_rock_mm, _rock_xforms, _hidden_rock, next_rock)


## Read-only diagnostics for reports / probes.
func get_diagnostics() -> Dictionary:
	return {
		"quality": _quality,
		"biome": String(_biome),
		"grass_total": _grass_total,
		"rock_total": _rock_total,
		"grass_hidden": _hidden_grass.size(),
		"rock_hidden": _hidden_rock.size(),
		"grass_attempts": _grass_attempts,
		"rock_attempts": _rock_attempts,
		"built": _built,
	}


func _clear() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_grass_mm = null
	_rock_mm = null
	_grass_xforms.clear()
	_rock_xforms.clear()
	_grass_positions = PackedVector2Array()
	_rock_positions = PackedVector2Array()
	_grass_grid.clear()
	_rock_grid.clear()
	_hidden_grass.clear()
	_hidden_rock.clear()
	_grass_total = 0
	_rock_total = 0
	_grass_attempts = 0
	_rock_attempts = 0
	_built = false
	set_meta(&"built", false)


func _build_grass(definition: MapDefinition, target: int, rng: RandomNumberGenerator, resources: Dictionary) -> void:
	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var positions := PackedVector2Array()
	var bounds: Rect2 = definition.playable_bounds.grow(-BOUNDS_INSET)
	var attempts: int = 0
	var max_attempts: int = target * 5 + 32
	while positions.size() < target and attempts < max_attempts:
		attempts += 1
		var x: float = rng.randf_range(bounds.position.x, bounds.end.x)
		var z: float = rng.randf_range(bounds.position.y, bounds.end.y)
		if not _spot_allowed(definition, x, z, resources, true):
			continue
		var y: float = _probe_y
		var s: float = rng.randf_range(0.8, 1.35)
		var sx: float = s * rng.randf_range(0.85, 1.18)
		var sy: float = s * rng.randf_range(0.82, 1.24)
		var basis: Basis = Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sx, sy, sx))
		positions.append(Vector2(x, z))
		xforms.append(Transform3D(basis, Vector3(x, y - 0.015, z)))
		colors.append(GroundCoverKit.grass_tint(rng, _biome))
	_grass_attempts = attempts
	_grass_positions = positions
	_grass_xforms = xforms
	_grass_grid = _build_grid(positions)
	_grass_mm = _make_multimesh("GrassTufts", GroundCoverKit.grass_mesh(), GroundCoverKit.grass_material(), xforms, colors)


func _build_rocks(definition: MapDefinition, target: int, rng: RandomNumberGenerator, resources: Dictionary) -> void:
	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var positions := PackedVector2Array()
	var bounds: Rect2 = definition.playable_bounds.grow(-BOUNDS_INSET)
	var attempts: int = 0
	var max_attempts: int = target * 5 + 32
	while positions.size() < target and attempts < max_attempts:
		attempts += 1
		var x: float = rng.randf_range(bounds.position.x, bounds.end.x)
		var z: float = rng.randf_range(bounds.position.y, bounds.end.y)
		if not _spot_allowed(definition, x, z, resources, false):
			continue
		var y: float = _probe_y
		var big: bool = rng.randf() < 0.30
		var s: float = rng.randf_range(0.42, 0.95) if big else rng.randf_range(0.16, 0.40)
		var basis: Basis = Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(
			s * rng.randf_range(0.85, 1.30), s * rng.randf_range(0.50, 0.82), s * rng.randf_range(0.85, 1.15)
		))
		positions.append(Vector2(x, z))
		xforms.append(Transform3D(basis, Vector3(x, y + s * 0.10, z)))
		colors.append(GroundCoverKit.rock_tint(rng, _biome))
	_rock_attempts = attempts
	_rock_positions = positions
	_rock_xforms = xforms
	_rock_grid = _build_grid(positions)
	_rock_mm = _make_multimesh("GroundRocks", GroundCoverKit.rock_mesh(), GroundCoverKit.rock_material(), xforms, colors)


func _make_multimesh(node_name: String, mesh: Mesh, material: Material, xforms: Array[Transform3D], colors: Array[Color]) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i: int in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = mm
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return mm


func _build_grid(positions: PackedVector2Array) -> Dictionary:
	var grid: Dictionary = {}
	for i: int in range(positions.size()):
		var p: Vector2 = positions[i]
		var key := Vector2i(int(floor(p.x / CELL_SIZE)), int(floor(p.y / CELL_SIZE)))
		var bucket: Array = grid.get(key, []) as Array
		if not grid.has(key):
			grid[key] = bucket
		bucket.append(i)
	return grid


func _hidden_for(grid: Dictionary, positions: PackedVector2Array, buildings: Array[Dictionary], grow_factor: float) -> Dictionary:
	var hidden: Dictionary = {}
	if grid.is_empty() or buildings.is_empty():
		return hidden
	for b: Dictionary in buildings:
		var hx: float = float(b.get("hx", 1.0)) + MASK_GROW
		var hz: float = float(b.get("hz", 1.0)) + MASK_GROW
		hx *= grow_factor
		hz *= grow_factor
		var bx: float = float(b.get("x", 0.0))
		var bz: float = float(b.get("z", 0.0))
		var yaw: float = float(b.get("yaw", 0.0))
		var cy: float = cos(yaw)
		var sy: float = sin(yaw)
		var reach: float = maxf(hx, hz)
		var cx0: int = int(floor((bx - reach) / CELL_SIZE))
		var cx1: int = int(floor((bx + reach) / CELL_SIZE))
		var cz0: int = int(floor((bz - reach) / CELL_SIZE))
		var cz1: int = int(floor((bz + reach) / CELL_SIZE))
		var inv_x: float = 1.0 / maxf(hx * hx, 0.0001)
		var inv_z: float = 1.0 / maxf(hz * hz, 0.0001)
		for cx: int in range(cx0, cx1 + 1):
			for cz: int in range(cz0, cz1 + 1):
				var bucket: Variant = grid.get(Vector2i(cx, cz), null)
				if bucket == null:
					continue
				for idx: int in (bucket as Array):
					if hidden.has(idx):
						continue
					var p: Vector2 = positions[idx]
					var dx: float = p.x - bx
					var dz: float = p.y - bz
					var lx: float = dx * cy - dz * sy
					var lz: float = dx * sy + dz * cy
					if lx * lx * inv_x + lz * lz * inv_z <= 1.0:
						hidden[idx] = true
	return hidden


func _apply_hidden(mm: MultiMesh, xforms: Array[Transform3D], previous: Dictionary, next: Dictionary) -> void:
	if mm == null:
		previous.clear()
		return
	for idx: int in previous.keys():
		if not next.has(idx):
			mm.set_instance_transform(idx as int, xforms[idx as int])
	for idx: int in next.keys():
		if not previous.has(idx):
			mm.set_instance_transform(idx as int, _zero_xform)
	previous.clear()
	for idx: int in next.keys():
		previous[idx] = true


func _resource_grid(map: Node3D, definition: MapDefinition) -> Dictionary:
	var grid: Dictionary = {}
	var entries: Array[Dictionary] = []
	if map != null and map.has_method("get_generated_resource_layout"):
		var raw: Variant = map.call("get_generated_resource_layout")
		if raw is Array:
			entries = raw as Array[Dictionary]
	if entries.is_empty():
		entries = MapGenerator.build_resource_layout(definition)
	for entry: Dictionary in entries:
		var kind: StringName = entry.get("kind", &"") as StringName
		if kind == &"fish":
			continue
		var pos: Vector2 = entry.get("pos", Vector2.ZERO) as Vector2
		var clearance: float = 1.1
		if kind == &"tree" or kind == &"sapling":
			clearance = 1.55
		elif kind == &"sheep" or kind == &"deer" or kind == &"boar":
			clearance = 1.35
		var key := Vector2i(int(floor(pos.x / CELL_SIZE)), int(floor(pos.y / CELL_SIZE)))
		var bucket: Array = grid.get(key, []) as Array
		if not grid.has(key):
			grid[key] = bucket
		bucket.append(Vector3(pos.x, pos.y, clearance))
	return grid


func _near_resource(resources: Dictionary, x: float, z: float) -> bool:
	if resources.is_empty():
		return false
	var cx: int = int(floor(x / CELL_SIZE))
	var cz: int = int(floor(z / CELL_SIZE))
	for ox: int in range(-1, 2):
		for oz: int in range(-1, 2):
			var bucket: Variant = resources.get(Vector2i(cx + ox, cz + oz), null)
			if bucket == null:
				continue
			for raw: Variant in (bucket as Array):
				var r: Vector3 = raw as Vector3
				var dx: float = x - r.x
				var dz: float = z - r.y
				if dx * dx + dz * dz < r.z * r.z:
					return true
	return false


func _spot_allowed(definition: MapDefinition, x: float, z: float, resources: Dictionary, grass: bool) -> bool:
	var bounds: Rect2 = definition.playable_bounds
	if not bounds.grow(-BOUNDS_INSET).has_point(Vector2(x, z)):
		return false
	if TerrainShape.is_water(definition, x, z, 0.55 if grass else 0.42):
		return false
	if TerrainShape.is_ford(definition, x, z):
		return false
	for ford: Vector2 in definition.ford_points:
		if Vector2(x, z).distance_to(ford) < definition.ford_radius + 0.45:
			return false
	for slot: int in range(definition.get_spawn_count()):
		if Vector2(x, z).distance_to(definition.get_spawn_xz(slot)) < SPAWN_CLEARANCE:
			return false
	if ValleyDressing._path_distance(definition, x, z) < (TRAIL_CLEAR_GRASS if grass else TRAIL_CLEAR_ROCK):
		return false
	if ValleyDressing._near_obstacle(definition, x, z, 1.25 if grass else 1.10):
		return false
	for pass_point: Vector2 in definition.pass_points:
		if Vector2(x, z).distance_to(pass_point) < 1.9:
			return false
	if definition.has_mountains() and TerrainShape.mountain_distance(definition, x, z) < 0.9:
		return false
	if _near_resource(resources, x, z):
		return false
	var step: float = 0.55
	var y: float = TerrainShape.height_at(definition, x, z)
	if definition.has_water() and y < definition.water_level + 0.08:
		return false
	var hx: float = TerrainShape.height_at(definition, x + step, z) - y
	var hz: float = TerrainShape.height_at(definition, x, z + step) - y
	var denom: float = 1.0 + (hx / step) * (hx / step) + (hz / step) * (hz / step)
	var ny: float = 1.0 / sqrt(denom)
	if ny < (0.90 if grass else 0.85):
		return false
	_probe_y = y
	return true
