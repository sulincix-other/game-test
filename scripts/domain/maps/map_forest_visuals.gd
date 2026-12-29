class_name MapForestVisuals
extends RefCounted
## Deterministic presentation-only resource variation shared by layout
## metadata, skirmish resource entities and network resource views.
##
## Standing trees get yaw 0..360 deg and scale 0.80..1.35 with a coherent
## center-vs-edge bias (larger trees cluster in high-density interior regions
## via a fixed-seed world-space Perlin field; soft edges and sparse regions
## lean smaller). Stone-type resource nodes (stone/gold/iron) get yaw
## 0..360 deg and a uniform deterministic scale 0.80..1.35. Both also receive a
## subtle deterministic HSV color-tone variation (Color.from_hsv, small
## hue/saturation/value jitter inside the species base hue family) quantized
## into 8 cached tone bins per source material so batching stays intact.
##
## Every value depends only on the node world position quantized to the
## network 0.05 m position quantum, so the local skirmish world (exact map
## position), layout entries and mirrored network views (snapped wire
## positions) compute identical transforms/tones without extra replication.
## Teammate/accessibility cues stay intact: placeholder team-blue materials
## and team markers are never tone-shifted, selection rings/collision radii
## are untouched and gameplay authority is unchanged.

const POS_QUANTUM: float = 0.05
const MIN_SCALE: float = 0.80
const MAX_SCALE: float = 1.35
const TREE_SCALE_BASE_LOW: float = 0.84
const TREE_SCALE_BASE_HIGH: float = 1.31
const TREE_SCALE_JITTER: float = 0.09
const COHERENT_FEATURE: float = 17.0
const COHERENT_LOW: float = 0.40
const COHERENT_HIGH: float = 0.68
const HASH_MASK: int = 0x7fffffff
const STONE_KINDS: Array[StringName] = [&"stone", &"gold", &"iron"]
const TONE_BINS: int = 8
const TONE_HUE_JITTER: float = 0.022
const TONE_SAT_JITTER: float = 0.06
const TONE_VALUE_JITTER: float = 0.07
const TEAM_MATERIAL_PREFIX: String = "placeholder_team_"
const PROTECTED_NODE_NAMES: Array[String] = [
	"TeamBaseDisc", "TeamShapeEmblem", "EnemyMarkerOutline", "TeamBanner", "GateMarker",
]

static var _tone_material_cache: Dictionary = {}


## Snaps [param point] to the 0.05 m shared position quantum.
static func quantize_position(point: Vector2) -> Vector2:
	return Vector2(snappedf(point.x, POS_QUANTUM), snappedf(point.y, POS_QUANTUM))


static func _cell_of(point: Vector2) -> Vector2i:
	var quantized: Vector2 = quantize_position(point)
	return Vector2i(int(round(quantized.x / POS_QUANTUM)), int(round(quantized.y / POS_QUANTUM)))


static func _mix(cell: Vector2i, salt: int) -> int:
	var h: int = (cell.x * 73856093) ^ (cell.y * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return h & HASH_MASK


static func _unit(hash_value: int) -> float:
	return float(hash_value & 0xffffff) / 16777216.0


static func is_stone_kind(resource_kind: StringName) -> bool:
	return STONE_KINDS.has(resource_kind)


## Deterministic yaw in radians [0, TAU) for a standing tree at [param pos].
static func tree_yaw(pos: Vector2) -> float:
	return _unit(_mix(_cell_of(pos), 1)) * TAU


## Deterministic tree scale in [0.80, 1.35]: larger in coherent high-density
## interior noise regions, smaller toward sparse edges, plus per-tree jitter.
static func tree_scale(pos: Vector2) -> float:
	var quantized: Vector2 = quantize_position(pos)
	var interior: float = smoothstep(
		COHERENT_LOW, COHERENT_HIGH,
		MapForestDensity.visual_value(quantized.x / COHERENT_FEATURE + 3.17, quantized.y / COHERENT_FEATURE - 5.41)
	)
	var base: float = lerpf(TREE_SCALE_BASE_LOW, TREE_SCALE_BASE_HIGH, interior)
	var jitter: float = (_unit(_mix(_cell_of(pos), 2)) - 0.5) * TREE_SCALE_JITTER
	return clampf(base + jitter, MIN_SCALE, MAX_SCALE)


## Deterministic yaw in radians [0, TAU) for a stone-type node at [param pos].
static func stone_yaw(pos: Vector2) -> float:
	return _unit(_mix(_cell_of(pos), 3)) * TAU


## Uniform deterministic stone-type scale in [0.80, 1.35].
static func stone_scale(pos: Vector2) -> float:
	return lerpf(MIN_SCALE, MAX_SCALE, _unit(_mix(_cell_of(pos), 4)))


## Presentation-only {yaw, scale} pair for a tree at [param pos].
static func tree_variation(pos: Vector2) -> Dictionary:
	return {"yaw": tree_yaw(pos), "scale": tree_scale(pos)}


## Presentation-only {yaw, scale} pair for a stone-type node at [param pos].
static func stone_variation(pos: Vector2) -> Dictionary:
	return {"yaw": stone_yaw(pos), "scale": stone_scale(pos)}


## Deterministic color-tone bin (0..7) for a resource node at [param pos].
static func tone_bin(pos: Vector2) -> int:
	return _mix(_cell_of(pos), 5) % TONE_BINS


## Returns a cached per-source tone-shifted copy of [param base]; team palette
## materials and non-StandardMaterial3D materials are returned unchanged.
static func tinted_material(base: Material, bin: int) -> Material:
	if base == null or not (base is StandardMaterial3D):
		return base
	var standard: StandardMaterial3D = base as StandardMaterial3D
	if standard.resource_name.begins_with(TEAM_MATERIAL_PREFIX):
		return base
	var key: String = "%d:%d" % [standard.get_instance_id(), bin]
	var cached: Variant = _tone_material_cache.get(key, null)
	if cached != null:
		return cached as Material
	var shifted: StandardMaterial3D = standard.duplicate() as StandardMaterial3D
	var hue_shift: float = sin(float(bin + 1) * 1.7) * TONE_HUE_JITTER
	var sat_factor: float = 1.0 + sin(float(bin) * 2.3 + 0.7) * TONE_SAT_JITTER
	var val_factor: float = 1.0 + sin(float(bin) * 3.1 + 1.9) * TONE_VALUE_JITTER
	shifted.albedo_color = _shift_color(standard.albedo_color, hue_shift, sat_factor, val_factor)
	if standard.emission_enabled:
		shifted.emission = _shift_color(standard.emission, hue_shift, sat_factor, val_factor)
	_tone_material_cache[key] = shifted
	return shifted


static func _shift_color(color: Color, hue_shift: float, sat_factor: float, val_factor: float) -> Color:
	var shifted_hue: float = fposmod(color.h + hue_shift, 1.0)
	return Color.from_hsv(shifted_hue, clampf(color.s * sat_factor, 0.0, 1.0), clampf(color.v * val_factor, 0.0, 1.0), color.a)


static func _is_protected_node(node: Node) -> bool:
	var current: Node = node
	while current != null:
		if PROTECTED_NODE_NAMES.has(String(current.name)):
			return true
		if current.has_meta(&"forest_tone_protected"):
			return true
		current = current.get_parent()
	return false


static func _collect_meshes(root: Node, found: Array[MeshInstance3D]) -> void:
	if root == null:
		return
	if root is MeshInstance3D:
		found.append(root as MeshInstance3D)
	for child: Node in root.get_children():
		_collect_meshes(child, found)


## Applies the cached HSV tone variation to neutral non-team meshes below
## [param root]; safe to call repeatedly (guarded with root metadata).
static func apply_color_tone(root: Node3D, pos: Vector2) -> void:
	if root == null:
		return
	var bin: int = tone_bin(pos)
	if root.has_meta(&"forest_tone_applied") and int(root.get_meta(&"forest_tone_applied")) == bin:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root, meshes)
	for mesh_instance: MeshInstance3D in meshes:
		if _is_protected_node(mesh_instance):
			continue
		var material: Material = null
		if mesh_instance.has_meta(&"forest_base_material"):
			material = mesh_instance.get_meta(&"forest_base_material") as Material
		else:
			material = mesh_instance.material_override
			if material == null:
				material = mesh_instance.get_active_material(0)
			if material != null and not (material is StandardMaterial3D):
				continue
			if material != null and (material as StandardMaterial3D).resource_name.begins_with(TEAM_MATERIAL_PREFIX):
				mesh_instance.set_meta(&"forest_tone_protected", true)
				continue
			mesh_instance.set_meta(&"forest_base_material", material)
		if material == null:
			continue
		mesh_instance.material_override = tinted_material(material, bin)
	root.set_meta(&"forest_tone_applied", bin)


## Applies presentation-only yaw/scale/tone to a resource visual root.
## Standing trees use density-biased scale; stone/gold/iron use uniform
## 0.80..1.35 scale; saplings, logs, stumps and regrowth reset to identity.
static func apply_resource_variation(
	root: Node3D, resource_kind: StringName, stage: StringName, pos: Vector3, _variant: StringName = &""
) -> void:
	if root == null:
		return
	var flat := Vector2(pos.x, pos.z)
	if resource_kind == &"tree" and stage == &"standing":
		root.rotation.y = tree_yaw(flat)
		var tree_scale_value: float = tree_scale(flat)
		root.scale = Vector3(tree_scale_value, tree_scale_value, tree_scale_value)
		apply_color_tone(root, flat)
	elif is_stone_kind(resource_kind) and stage == &"intact":
		root.rotation.y = stone_yaw(flat)
		var stone_scale_value: float = stone_scale(flat)
		root.scale = Vector3(stone_scale_value, stone_scale_value, stone_scale_value)
		apply_color_tone(root, flat)
	else:
		root.rotation.y = 0.0
		root.scale = Vector3.ONE


## Back-compat alias for tree-focused callers.
static func apply_tree_variation(
	root: Node3D, resource_kind: StringName, stage: StringName, pos: Vector3, variant: StringName = &""
) -> void:
	apply_resource_variation(root, resource_kind, stage, pos, variant)


## Test/probe helper: clears the cached tone-material copies.
static func clear_tone_cache() -> void:
	_tone_material_cache.clear()
