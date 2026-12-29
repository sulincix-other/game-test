class_name BuildingGroundPatches
extends Node3D
## Visual-only dirt/stone ground patches draped under building footprints.
## Each patch is a terrain-conforming disc mesh (height sampled per vertex from
## TerrainShape, lifted 5.5 cm) with a feathered, noise-mottled shader rim; no
## physics, navigation or gameplay effect. Patches are pooled, capped and
## removed when their building disappears.

const PATCH_SHADER_PATH: String = "res://scripts/presentation/environment/building_ground_patch.gdshader"
const MAX_PATCHES: int = 64
const SEGMENTS: int = 18
const RING_RADII: Array[float] = [0.32, 0.60, 0.82, 1.0]
const LIFT: float = 0.085
const POOL_LIMIT: int = 8
const NORMAL_STEP: float = 0.35
const SEED_SALT: String = "bannerfall.building_patch"

class PatchRecord extends RefCounted:
	var instance: MeshInstance3D = null
	var signature: String = ""
	var field_mesh: ArrayMesh = null

static var _shader: Shader = null

var _definition: MapDefinition = null
var _biome: StringName = &"meadow"
var _material: ShaderMaterial = null
var _active: Dictionary = {}
var _pool: Array[MeshInstance3D] = []


func clear_patches() -> void:
	for id: int in _active.keys():
		_release_record(id as int)
	_active.clear()


func configure(definition: MapDefinition, biome: StringName) -> void:
	clear_patches()
	_definition = definition
	_biome = ValleyGround.normalize_biome(biome)
	_ensure_material()


## Rebuilds patch nodes from building descriptors:
## {"id", "x", "z", "yaw", "hx", "hz", "patch"} (hx/hz already include margin).
func sync(buildings: Array[Dictionary]) -> void:
	if _material == null or _definition == null:
		return
	var seen: Dictionary = {}
	for b: Dictionary in buildings:
		if not bool(b.get("patch", true)):
			continue
		var id: int = int(b.get("id", 0))
		if _active.size() >= MAX_PATCHES and not _active.has(id):
			continue
		seen[id] = true
		var hx: float = float(b.get("hx", 1.5))
		var hz: float = float(b.get("hz", 1.5))
		var x: float = float(b.get("x", 0.0))
		var z: float = float(b.get("z", 0.0))
		var yaw: float = float(b.get("yaw", 0.0))
		var signature: String = "%.2f,%.2f,%.3f,%.2f,%.2f" % [x, z, yaw, hx, hz]
		var record: PatchRecord = _active.get(id, null) as PatchRecord
		if record == null:
			record = _acquire_record()
			_active[id] = record
		if record.signature == signature:
			continue
		record.signature = signature
		record.field_mesh = _build_mesh(x, z, yaw, hx, hz)
		record.instance.mesh = record.field_mesh
		record.instance.visible = true
	for id: int in _active.keys():
		if not seen.has(id):
			_release_record(id as int)


## Read-only diagnostics for reports / probes.
func get_diagnostics() -> Dictionary:
	return {
		"active_patches": _active.size(),
		"pool_size": _pool.size(),
		"max_patches": MAX_PATCHES,
	}


func _ensure_material() -> void:
	if _shader == null and ResourceLoader.exists(PATCH_SHADER_PATH):
		_shader = load(PATCH_SHADER_PATH) as Shader
	if _shader == null:
		return
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = _shader
		_material.resource_name = "BuildingGroundPatch"
		_material.render_priority = 2
	var palette: Dictionary = ValleyGround.get_palette(_biome)
	var terrain: Dictionary = palette["terrain"] as Dictionary
	var earth: Color = terrain["earth"] as Color
	var trail: Color = terrain["trail"] as Color
	var rock: Color = terrain["rock"] as Color
	var dry: Color = terrain["dry"] as Color
	_material.set_shader_parameter("dirt_color", earth.darkened(0.20).lerp(trail, 0.30))
	_material.set_shader_parameter("stone_color", rock.darkened(0.06))
	_material.set_shader_parameter("rim_color", trail.darkened(0.10).lerp(dry, 0.25))
	if _definition != null and not GraphicsSettingsApplier.is_headless():
		var seed_value: int = int(_definition.terrain_seed)
		_material.set_shader_parameter("noise_tex", TerrainNoiseLut.get_detail_texture(seed_value))
		_material.set_shader_parameter("noise_ready", 1.0)
	else:
		_material.set_shader_parameter("noise_ready", 0.0)


func _acquire_record() -> PatchRecord:
	var record := PatchRecord.new()
	if not _pool.is_empty():
		record.instance = _pool.pop_back()
		record.instance.visible = true
	else:
		var instance := MeshInstance3D.new()
		instance.name = "GroundPatch"
		instance.material_override = _material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		record.instance = instance
	return record


func _release_record(id: int) -> void:
	var record: PatchRecord = _active.get(id, null) as PatchRecord
	if record == null:
		return
	_active.erase(id)
	if record.instance != null:
		record.instance.visible = false
		record.instance.mesh = null
		if _pool.size() < POOL_LIMIT:
			_pool.append(record.instance)
		else:
			remove_child(record.instance)
			record.instance.free()
	record.field_mesh = null


func _build_mesh(cx: float, cz: float, yaw: float, hx: float, hz: float) -> ArrayMesh:
	var cy: float = cos(yaw)
	var sy: float = sin(yaw)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center: Dictionary = _vertex(cx, cz, 0.0, 0.0, hx, hz, cy, sy)
	var rings: Array = []
	for ring_index: int in range(RING_RADII.size()):
		var r: float = RING_RADII[ring_index]
		var ring: Array = []
		for segment: int in range(SEGMENTS):
			var angle: float = TAU * float(segment) / float(SEGMENTS)
			var ux: float = cos(angle) * r
			var uz: float = sin(angle) * r
			ring.append(_vertex(cx, cz, ux, uz, hx, hz, cy, sy))
		rings.append(ring)
	for segment: int in range(SEGMENTS):
		var next: int = (segment + 1) % SEGMENTS
		var inner0: Dictionary = rings[0][segment] as Dictionary
		var inner1: Dictionary = rings[0][next] as Dictionary
		_emit(surface, center, inner0, inner1)
		for ring_index: int in range(1, RING_RADII.size()):
			var prev: Array = rings[ring_index - 1] as Array
			var cur: Array = rings[ring_index] as Array
			var a0: Dictionary = prev[segment] as Dictionary
			var a1: Dictionary = prev[next] as Dictionary
			var b0: Dictionary = cur[segment] as Dictionary
			var b1: Dictionary = cur[next] as Dictionary
			_emit(surface, a0, b0, b1)
			_emit(surface, a0, b1, a1)
	return surface.commit()


func _vertex(cx: float, cz: float, ux: float, uz: float, hx: float, hz: float, cy: float, sy: float) -> Dictionary:
	var lx: float = ux * hx
	var lz: float = uz * hz
	var wx: float = cx + (lx * cy + lz * sy)
	var wz: float = cz + (-lx * sy + lz * cy)
	var y: float = TerrainShape.height_at(_definition, wx, wz)
	if _definition.has_water():
		y = maxf(y, float(_definition.water_level) + 0.02)
	var dhx: float = TerrainShape.height_at(_definition, wx + NORMAL_STEP, wz) - TerrainShape.height_at(_definition, wx - NORMAL_STEP, wz)
	var dhz: float = TerrainShape.height_at(_definition, wx, wz + NORMAL_STEP) - TerrainShape.height_at(_definition, wx, wz - NORMAL_STEP)
	var normal: Vector3 = Vector3(-dhx, 2.0 * NORMAL_STEP, -dhz).normalized()
	return {
		"p": Vector3(wx, y + LIFT, wz),
		"n": normal,
		"uv": Vector2(ux, uz),
	}


func _emit(surface: SurfaceTool, a: Dictionary, b: Dictionary, c: Dictionary) -> void:
	var pa: Vector3 = a["p"] as Vector3
	var pb: Vector3 = b["p"] as Vector3
	var pc: Vector3 = c["p"] as Vector3
	var verts: Array[Dictionary] = [a, b, c]
	if (pb - pa).cross(pc - pa).y > 0.0:
		verts = [a, c, b]
	for v: Dictionary in verts:
		surface.set_normal(v["n"] as Vector3)
		surface.set_uv(v["uv"] as Vector2)
		surface.add_vertex(v["p"] as Vector3)
