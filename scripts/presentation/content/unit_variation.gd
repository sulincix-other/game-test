class_name UnitVariation
extends RefCounted
## Deterministic, subtle per-instance visual variation for units and heroes.
##
## Purely presentation: computes a small descriptor from a seed key + model key
## (no RNG, clock or global state) and applies height/bulk scale, micro yaw and
## a faint non-team palette tint to a model root inside a VisualRoot. Gameplay
## collision, selection radii, speed, health and animation timings are untouched.

const META_VARIATION: StringName = &"unit_variation"
const META_MODEL_REF: StringName = &"unit_variation_model"
const META_SEED: StringName = &"unit_variation_seed"
const META_KEY: StringName = &"unit_variation_key"
const META_BASE_SCALE: StringName = &"unit_variation_base_scale"
const META_BASE_YAW: StringName = &"unit_variation_base_yaw"
const META_TOUCHED_SURFACES: StringName = &"unit_variation_touched_surfaces"
const META_BASE_OVERRIDE: StringName = &"unit_variation_base_override"
const META_DIRECT_BASE_POS: StringName = &"unit_variation_direct_base_pos"
const META_DIRECT_BASE_ROT: StringName = &"unit_variation_direct_base_rot"
const META_DIRECT_BASE_SCALE: StringName = &"unit_variation_direct_base_scale"

const HEIGHT_HALF_RANGE: float = 0.033
const BULK_HALF_RANGE: float = 0.015
const YAW_HALF_RANGE: float = 0.0261799388
const HUE_LEVELS: Array[float] = [-0.006, 0.0, 0.006]
const VALUE_LEVELS: Array[float] = [0.96, 1.0, 1.04]
const SATURATION_LEVELS: Array[float] = [0.975, 1.0, 1.025]
const MAX_TINT_BUCKETS: int = 27

const EXCLUDED_NAMES: Array[String] = [
	"teambasedisc", "teambanner", "selectionindicator", "fallbackvisual", "unitvariationroot",
]
const EMISSIVE_TOKENS: Array[String] = ["glow", "ember", "flame", "window", "rune", "spark"]

static var _tint_cache: Dictionary = {}


## Pure deterministic descriptor for [param seed_key] + [param model_key].
## Ranges: height 1.0 +/- 0.033, bulk 1.0 +/- 0.015, yaw +/- 1.5 deg,
## phase [0, TAU), tint buckets 3x3x3 (hue +/- 0.006, value 0.96..1.04,
## saturation 0.975..1.025).
static func compute(seed_key: int, model_key: StringName) -> Dictionary:
	var key_hash: int = _hash_string(String(model_key))
	var height_01: float = _unit_float(_mix(seed_key, key_hash, 0x11))
	var bulk_01: float = _unit_float(_mix(seed_key, key_hash, 0x29))
	var yaw_01: float = _unit_float(_mix(seed_key, key_hash, 0x3d))
	var phase_01: float = _unit_float(_mix(seed_key, key_hash, 0x53))
	var tint_bits: int = _mix(seed_key, key_hash, 0x6b)
	var hue_index: int = tint_bits % 3
	var value_index: int = (tint_bits / 3) % 3
	var saturation_index: int = (tint_bits / 9) % 3
	var tint_bucket: int = hue_index * 9 + value_index * 3 + saturation_index
	return {
		"seed": seed_key,
		"model_key": model_key,
		"height": 1.0 + (height_01 * 2.0 - 1.0) * HEIGHT_HALF_RANGE,
		"bulk": 1.0 + (bulk_01 * 2.0 - 1.0) * BULK_HALF_RANGE,
		"yaw": (yaw_01 * 2.0 - 1.0) * YAW_HALF_RANGE,
		"phase": minf(phase_01 * TAU, TAU - 0.000001),
		"tint_bucket": tint_bucket,
		"tint_hue_shift": HUE_LEVELS[hue_index],
		"tint_value_scale": VALUE_LEVELS[value_index],
		"tint_saturation_scale": SATURATION_LEVELS[saturation_index],
	}


## Number of cached tinted material variants (<= base materials * 27).
static func get_material_tint_cache_size() -> int:
	return _tint_cache.size()


## Clears cached tinted materials (tests and teardown only).
static func clear_cache() -> void:
	_tint_cache.clear()


static func _hash_string(text: String) -> int:
	var h: int = 2166136261
	for index: int in range(text.length()):
		h = ((h ^ text.unicode_at(index)) * 16777619) & 0x7fffffff
	return h


static func _mix(seed_key: int, key_hash: int, salt: int) -> int:
	var seed_bits: int = seed_key & 0x7fffffff
	var x: int = (seed_bits * 374761393 + key_hash * 668265263 + salt * 1442695041 + 1013904223) & 0x7fffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
	x = ((x ^ (x >> 16)) * 2654435761) & 0x7fffffff
	x = x ^ (x >> 15)
	return x & 0x7fffffff


static func _unit_float(hash_value: int) -> float:
	return float(hash_value & 0xFFFFFF) / 16777216.0


## Applies the deterministic variation to [param model_root]. Idempotent for the
## same seed/model; a different seed re-applies from the recorded base scale/yaw
## without stacking. Returns the applied descriptor (or {} for invalid input).
static func apply_to_model(model_root: Node3D, seed_key: int, model_key: StringName) -> Dictionary:
	if model_root == null or not is_instance_valid(model_root):
		return {}
	var previous_seed: Variant = null
	var previous_key: Variant = null
	if model_root.has_meta(META_SEED):
		previous_seed = model_root.get_meta(META_SEED)
	if model_root.has_meta(META_KEY):
		previous_key = model_root.get_meta(META_KEY)
	if previous_seed != null and previous_key != null \
			and int(previous_seed) == seed_key and StringName(str(previous_key)) == model_key:
		if model_root.has_meta(META_VARIATION):
			var stored: Variant = model_root.get_meta(META_VARIATION)
			if stored is Dictionary:
				return stored as Dictionary
	var descriptor: Dictionary = compute(seed_key, model_key)
	var base_scale: Vector3 = model_root.scale
	if model_root.has_meta(META_BASE_SCALE):
		var stored_scale: Variant = model_root.get_meta(META_BASE_SCALE)
		if stored_scale is Vector3:
			base_scale = stored_scale as Vector3
	else:
		model_root.set_meta(META_BASE_SCALE, base_scale)
	var base_yaw: float = model_root.rotation.y
	if model_root.has_meta(META_BASE_YAW):
		var stored_yaw: Variant = model_root.get_meta(META_BASE_YAW)
		if stored_yaw is float or stored_yaw is int:
			base_yaw = float(stored_yaw)
	else:
		model_root.set_meta(META_BASE_YAW, base_yaw)
	var height: float = float(descriptor["height"])
	var bulk: float = float(descriptor["bulk"])
	var yaw: float = float(descriptor["yaw"])
	model_root.scale = base_scale * Vector3(bulk, height, bulk)
	model_root.rotation.y = base_yaw + yaw
	_apply_tint(model_root, descriptor)
	model_root.set_meta(META_VARIATION, descriptor)
	model_root.set_meta(META_SEED, seed_key)
	model_root.set_meta(META_KEY, model_key)
	return descriptor


## Applies variation to the model root found inside [param visual_root], leaving
## team markers/banners/selection/fallback visuals untouched.
static func apply_to_visual_root(visual_root: Node3D, seed_key: int, model_key: StringName) -> Dictionary:
	if visual_root == null or not is_instance_valid(visual_root):
		return {}
	# Direct-mesh VisualRoots store their descriptor on the root itself.
	if visual_root.has_meta(META_SEED) and visual_root.has_meta(META_KEY) \
			and visual_root.has_meta(META_VARIATION):
		if int(visual_root.get_meta(META_SEED)) == seed_key \
				and StringName(str(visual_root.get_meta(META_KEY))) == model_key:
			var cached: Variant = visual_root.get_meta(META_VARIATION)
			if cached is Dictionary:
				return cached as Dictionary
	var model_root: Node3D = _resolve_model_root(visual_root)
	if model_root != null:
		var descriptor: Dictionary = apply_to_model(model_root, seed_key, model_key)
		if not descriptor.is_empty():
			visual_root.set_meta(META_MODEL_REF, model_root)
		return descriptor
	# Hero VisualRoots usually hold direct mesh children (no group model node).
	# Leave those nodes in place so hero limb paths stay stable and vary their
	# local transforms around the VisualRoot origin instead.
	if _direct_mesh_candidates(visual_root).size() > 1:
		return _apply_to_direct_meshes(visual_root, seed_key, model_key)
	return {}


## Returns the applied descriptor for a model root or VisualRoot ({} if none).
static func get_applied_variation(model_or_visual_root: Node) -> Dictionary:
	if model_or_visual_root == null or not is_instance_valid(model_or_visual_root):
		return {}
	if model_or_visual_root.has_meta(META_VARIATION):
		var stored: Variant = model_or_visual_root.get_meta(META_VARIATION)
		if stored is Dictionary:
			return stored as Dictionary
	if model_or_visual_root.has_meta(META_MODEL_REF):
		var ref: Variant = model_or_visual_root.get_meta(META_MODEL_REF)
		if ref is Node3D and is_instance_valid(ref as Node3D):
			return get_applied_variation(ref as Node3D)
	return {}


static func _resolve_model_root(visual_root: Node3D) -> Node3D:
	if visual_root.has_meta(META_MODEL_REF):
		var ref: Variant = visual_root.get_meta(META_MODEL_REF)
		if ref is Node3D and is_instance_valid(ref as Node3D) and (ref as Node3D).get_parent() == visual_root:
			return ref as Node3D
	var candidates: Array[Node3D] = []
	for child: Node in visual_root.get_children():
		if child is Node3D and is_instance_valid(child) and not _is_excluded_node(child):
			candidates.append(child as Node3D)
	for candidate: Node3D in candidates:
		if not (candidate is MeshInstance3D):
			return candidate
	if candidates.size() == 1:
		return candidates[0]
	return null


static func _direct_mesh_candidates(visual_root: Node3D) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	for child: Node in visual_root.get_children():
		if child is MeshInstance3D and is_instance_valid(child) and not _is_excluded_node(child):
			result.append(child as MeshInstance3D)
	return result


static func _apply_to_direct_meshes(visual_root: Node3D, seed_key: int, model_key: StringName) -> Dictionary:
	var meshes: Array[MeshInstance3D] = _direct_mesh_candidates(visual_root)
	if meshes.is_empty():
		return {}
	var descriptor: Dictionary = compute(seed_key, model_key)
	var height: float = float(descriptor["height"])
	var bulk: float = float(descriptor["bulk"])
	var yaw: float = float(descriptor["yaw"])
	for mesh_instance: MeshInstance3D in meshes:
		if not mesh_instance.has_meta(META_DIRECT_BASE_POS):
			mesh_instance.set_meta(META_DIRECT_BASE_POS, mesh_instance.position)
		if not mesh_instance.has_meta(META_DIRECT_BASE_ROT):
			mesh_instance.set_meta(META_DIRECT_BASE_ROT, mesh_instance.rotation)
		if not mesh_instance.has_meta(META_DIRECT_BASE_SCALE):
			mesh_instance.set_meta(META_DIRECT_BASE_SCALE, mesh_instance.scale)
		var base_pos: Vector3 = mesh_instance.get_meta(META_DIRECT_BASE_POS)
		var base_rot: Vector3 = mesh_instance.get_meta(META_DIRECT_BASE_ROT)
		var base_scale: Vector3 = mesh_instance.get_meta(META_DIRECT_BASE_SCALE)
		var scaled_pos := Vector3(base_pos.x * bulk, base_pos.y * height, base_pos.z * bulk)
		mesh_instance.position = scaled_pos.rotated(Vector3.UP, yaw)
		mesh_instance.rotation = Vector3(base_rot.x, base_rot.y + yaw, base_rot.z)
		mesh_instance.scale = Vector3(base_scale.x * bulk, base_scale.y * height, base_scale.z * bulk)
		_tint_mesh(mesh_instance, descriptor)
	visual_root.set_meta(META_VARIATION, descriptor)
	visual_root.set_meta(META_SEED, seed_key)
	visual_root.set_meta(META_KEY, model_key)
	return descriptor


static func _is_excluded_node(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return true
	if node.has_meta(&"model_exclude"):
		return true
	var lower: String = String(node.name).to_lower()
	for excluded: String in EXCLUDED_NAMES:
		if lower == excluded or lower.contains("teambase") or lower.contains("teambanner") or lower.contains("fallbackvisual") or lower.contains("selection"):
			return true
	return false


static func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_meshes(child, out)


static func _is_tintable(material: Material) -> bool:
	if material == null or not (material is StandardMaterial3D):
		return false
	var std: StandardMaterial3D = material as StandardMaterial3D
	var name: String = std.resource_name
	var lower: String = name.to_lower()
	if name.begins_with("placeholder_team") or lower.contains("team_"):
		return false
	if std.emission_enabled:
		return false
	for token: String in EMISSIVE_TOKENS:
		if lower.contains(token):
			return false
	return true


static func _apply_tint(model_root: Node3D, descriptor: Dictionary) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model_root, meshes)
	for mesh_instance: MeshInstance3D in meshes:
		_tint_mesh(mesh_instance, descriptor)


static func _tint_mesh(mesh_instance: MeshInstance3D, descriptor: Dictionary) -> void:
	_clear_mesh_tint(mesh_instance)
	var mesh: Mesh = mesh_instance.mesh
	var base_override: Material = mesh_instance.material_override
	# A tintable material_override broadcasts over every surface and wins
	# over surface overrides, so swap it for the cached copy, remember the
	# original, and mirror the tint onto surface overrides as well.
	if base_override != null:
		if _is_tintable(base_override):
			var tinted_override: StandardMaterial3D = _get_tinted_material(
				base_override as StandardMaterial3D, descriptor
			)
			mesh_instance.set_meta(META_BASE_OVERRIDE, base_override)
			mesh_instance.material_override = tinted_override
			var override_touched: Array[int] = []
			var surface_count: int = mesh.get_surface_count() if mesh != null else 1
			for surface_index: int in range(maxi(surface_count, 1)):
				mesh_instance.set_surface_override_material(surface_index, tinted_override)
				override_touched.append(surface_index)
			mesh_instance.set_meta(META_TOUCHED_SURFACES, override_touched)
		# Non-tintable overrides (team, emissive, shaders) stay untouched.
		return
	if mesh == null:
		return
	var touched: Array[int] = []
	for surface_index: int in range(mesh.get_surface_count()):
		var base_material: Material = mesh_instance.get_active_material(surface_index)
		if base_material == null:
			base_material = mesh.surface_get_material(surface_index)
		if not _is_tintable(base_material):
			continue
		var tinted: StandardMaterial3D = _get_tinted_material(base_material as StandardMaterial3D, descriptor)
		mesh_instance.set_surface_override_material(surface_index, tinted)
		touched.append(surface_index)
	if not touched.is_empty():
		mesh_instance.set_meta(META_TOUCHED_SURFACES, touched)


static func _clear_mesh_tint(mesh_instance: MeshInstance3D) -> void:
	if mesh_instance.has_meta(META_BASE_OVERRIDE):
		var original: Variant = mesh_instance.get_meta(META_BASE_OVERRIDE)
		if original is Material and is_instance_valid(original as Material):
			mesh_instance.material_override = original as Material
		mesh_instance.remove_meta(META_BASE_OVERRIDE)
	if not mesh_instance.has_meta(META_TOUCHED_SURFACES):
		return
	var touched: Variant = mesh_instance.get_meta(META_TOUCHED_SURFACES)
	if touched is Array:
		for raw_index: Variant in touched as Array:
			mesh_instance.set_surface_override_material(int(raw_index), null)
	mesh_instance.remove_meta(META_TOUCHED_SURFACES)


static func _get_tinted_material(base: StandardMaterial3D, descriptor: Dictionary) -> StandardMaterial3D:
	var bucket: int = int(descriptor.get("tint_bucket", 0))
	var cache_key: String = "%d|%d" % [base.get_instance_id(), bucket]
	if _tint_cache.has(cache_key):
		return _tint_cache[cache_key] as StandardMaterial3D
	var tinted: StandardMaterial3D = base.duplicate() as StandardMaterial3D
	var albedo: Color = base.albedo_color
	var hue: float = fposmod(albedo.h + float(descriptor.get("tint_hue_shift", 0.0)), 1.0)
	var saturation: float = clampf(albedo.s * float(descriptor.get("tint_saturation_scale", 1.0)), 0.0, 1.0)
	var value: float = clampf(albedo.v * float(descriptor.get("tint_value_scale", 1.0)), 0.0, 1.0)
	tinted.albedo_color = Color.from_hsv(hue, saturation, value, albedo.a)
	tinted.resource_name = base.resource_name
	_tint_cache[cache_key] = tinted
	return tinted
