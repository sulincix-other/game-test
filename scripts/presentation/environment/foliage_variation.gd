class_name FoliageVariation
extends RefCounted
## Deterministic scale / yaw / HSV tint helpers for decorative foliage, trees,
## rocks and stone dressing. Pure math on a caller-provided RNG so every builder
## keeps its own reproducible seed stream. No scene-tree or gameplay access.

const SCALE_MIN: float = 0.8
const SCALE_MAX: float = 1.35
const DEFAULT_HUE_JITTER: float = 0.028
const DEFAULT_SAT_JITTER: float = 0.12
const DEFAULT_VAL_JITTER: float = 0.16


## Random decorative scale in [constant SCALE_MIN]..[constant SCALE_MAX] by default.
static func scale(rng: RandomNumberGenerator, min_scale: float = SCALE_MIN, max_scale: float = SCALE_MAX) -> float:
	return rng.randf_range(min_scale, max_scale)


## Random Y rotation across the full turn.
static func yaw(rng: RandomNumberGenerator) -> float:
	return rng.randf_range(0.0, TAU)


## Subtle HSV tint around [param base]; hue wraps, saturation/value clamp to 1.
static func tint(
	base: Color,
	rng: RandomNumberGenerator,
	hue_jitter: float = DEFAULT_HUE_JITTER,
	sat_jitter: float = DEFAULT_SAT_JITTER,
	val_jitter: float = DEFAULT_VAL_JITTER
) -> Color:
	var h: float = base.h
	var s: float = base.s
	var v: float = base.v
	h = fposmod(h + rng.randf_range(-hue_jitter, hue_jitter), 1.0)
	s = clampf(s * (1.0 + rng.randf_range(-sat_jitter, sat_jitter)), 0.0, 1.0)
	v = clampf(v * (1.0 + rng.randf_range(-val_jitter, val_jitter)), 0.0, 1.0)
	return Color.from_hsv(h, s, v, base.a)


## Applies [method tint] to a material's albedo by duplicating it (used when a
## shared decorative material would otherwise leak tint across instances).
static func tinted_material(base: Material, rng: RandomNumberGenerator) -> Material:
	if base is StandardMaterial3D:
		var copy: StandardMaterial3D = (base as StandardMaterial3D).duplicate() as StandardMaterial3D
		copy.albedo_color = tint(copy.albedo_color, rng)
		return copy
	return base


## Recursively tints StandardMaterial3D overrides/surfaces on a decorative
## placeholder model so trees sharing a factory model still vary per instance.
static func apply_model_tint(root: Node3D, rng: RandomNumberGenerator) -> void:
	if root == null:
		return
	var meshes: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		meshes.append(root as MeshInstance3D)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		meshes.append(node as MeshInstance3D)
	var cache: Dictionary = {}
	for mesh: MeshInstance3D in meshes:
		var source: Material = mesh.material_override
		if source is StandardMaterial3D:
			var key: int = source.get_instance_id()
			if not cache.has(key):
				cache[key] = tinted_material(source, rng)
			mesh.material_override = cache[key] as Material
			continue
		if mesh.mesh == null:
			continue
		for surface_index: int in range(mesh.mesh.get_surface_count()):
			var surface_mat: Material = mesh.get_active_material(surface_index)
			if surface_mat is StandardMaterial3D:
				var key: int = surface_mat.get_instance_id()
				if not cache.has(key):
					cache[key] = tinted_material(surface_mat, rng)
				mesh.set_surface_override_material(surface_index, cache[key] as Material)
