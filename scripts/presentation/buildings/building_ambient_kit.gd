class_name BuildingAmbientKit
extends RefCounted
## Name-pattern classifier, metadata tagger and additive primitive decorator for
## ambient building animations.
##
## Factory models stay untouched: [method decorate] runs once per built model
## root at presentation time. It tags existing Node3D groups by name pattern,
## applies the curated [BuildingAmbientSpecs] overrides (exact names, twin
## groups / loose meshes matched by root-relative position) and adds small
## primitive props for buildings without a suitable animated group. Gameplay
## logic never reads any of this; only [BuildingAmbientAnimator] does.

const MOTION_SPIN_X: StringName = &"spin_x"
const MOTION_SPIN_Y: StringName = &"spin_y"
const MOTION_SPIN_Z: StringName = &"spin_z"
const MOTION_SWAY_X: StringName = &"sway_x"
const MOTION_SWAY_Y: StringName = &"sway_y"
const MOTION_SWAY_Z: StringName = &"sway_z"
const MOTION_BOB_Y: StringName = &"bob_y"
const MOTION_PULSE: StringName = &"pulse"
const MOTIONS: Array[StringName] = [
	MOTION_SPIN_X, MOTION_SPIN_Y, MOTION_SPIN_Z,
	MOTION_SWAY_X, MOTION_SWAY_Y, MOTION_SWAY_Z,
	MOTION_BOB_Y, MOTION_PULSE,
]

const META_MOTION: StringName = &"ambient_motion"
const META_SPEED: StringName = &"ambient_speed"
const META_AMPLITUDE: StringName = &"ambient_amplitude"
const META_PHASE: StringName = &"ambient_phase"
const META_DECORATED: StringName = &"ambient_decorated"
const META_MOTION_COUNT: StringName = &"ambient_motion_count"

const GENERIC_FALLBACK_HEIGHT: float = 0.95
const GENERIC_FALLBACK_CLOTH: Vector2 = Vector2(0.62, 0.40)


## Decorates [param model_root] for [param building_id] (falls back to
## [param model_key] for the spec lookup) and returns the number of animated
## nodes. Idempotent: repeated calls return the cached motion count.
static func decorate(model_root: Node3D, building_id: StringName, model_key: StringName = &"") -> int:
	if model_root == null or not is_instance_valid(model_root):
		return 0
	if bool(model_root.get_meta(META_DECORATED, false)):
		return get_motion_count(model_root)
	var lookup_id: StringName = building_id if building_id != &"" else model_key
	var spec: Dictionary = BuildingAmbientSpecs.get_spec(lookup_id)
	var tagged: Dictionary = {}
	_apply_spec_nodes(model_root, spec, tagged)
	_classify_children(model_root, model_root, Transform3D.IDENTITY, tagged)
	_apply_spec_positions(model_root, spec, &"positions", false, tagged)
	_apply_spec_positions(model_root, spec, &"mesh_positions", true, tagged)
	var count: int = tagged.size()
	count += _apply_decor(model_root, spec)
	if count == 0:
		count += _add_generic_fallback(model_root)
	model_root.set_meta(META_DECORATED, true)
	model_root.set_meta(META_MOTION_COUNT, count)
	return count


## Tags [param node] with the ambient metadata contract.
static func tag_motion(node: Node3D, motion: StringName, speed: float, amplitude: float, phase: float = 0.0) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.set_meta(META_MOTION, motion)
	node.set_meta(META_SPEED, speed)
	node.set_meta(META_AMPLITUDE, amplitude)
	node.set_meta(META_PHASE, phase)


## True when [param node] carries a supported ambient motion tag.
static func is_ambient_node(node: Node) -> bool:
	if node == null or not is_instance_valid(node) or not node.has_meta(META_MOTION):
		return false
	return MOTIONS.has(StringName(node.get_meta(META_MOTION, &"")))


## Collects every tagged node under [param root] (root included) without
## modifying the tree. Order is deterministic depth-first pre-order.
static func collect_motion_nodes(root: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if root == null or not is_instance_valid(root):
		return out
	if root is Node3D and is_ambient_node(root):
		out.append(root as Node3D)
	_collect_nodes(root, out)
	return out


## Number of tagged ambient nodes currently under [param root].
static func get_motion_count(root: Node) -> int:
	return collect_motion_nodes(root).size()


## Classifies one node name (case-insensitive) into a motion rule dictionary
## ({"motion", "speed", "amplitude"}), or an empty dictionary when unmatched.
static func rule_for(node_name: String) -> Dictionary:
	var lower: String = node_name.to_lower()
	if lower.is_empty() or lower.begins_with("@"):
		return {}
	if lower.ends_with("banners") or lower.ends_with("lanterns") or lower.ends_with("lamps"):
		return {}
	if lower.contains("pole"):
		return {}
	if lower.contains("sail"):
		return _r(MOTION_SPIN_Z, 0.55, 0.0)
	if lower.contains("cogwheel") or lower.contains("gear"):
		return _r(MOTION_SPIN_Z, 0.8, 0.0)
	if lower.contains("wheel") or lower.contains("winch") or lower.contains("paddle"):
		return _r(MOTION_SPIN_X, 1.1, 0.0)
	if lower.contains("vane"):
		return _r(MOTION_SPIN_Y, 0.9, 0.0)
	if lower.contains("astrolabe"):
		return _r(MOTION_SPIN_Z, 0.55, 0.0)
	if lower.contains("flag") or lower.contains("pennant") or lower.contains("gatebanner"):
		var pole_flag: bool = not lower.contains("pennant") or lower.contains("flag") or lower.contains("gatebanner")
		return _r(MOTION_SWAY_Z, 2.0, 0.055 if pole_flag else 0.12)
	if lower.contains("banner"):
		return _r(MOTION_SWAY_Z, 2.0, 0.12)
	if lower.contains("awning"):
		return _r(MOTION_SWAY_X, 1.5, 0.03)
	if lower.contains("rug") or lower.contains("curtain"):
		return _r(MOTION_SWAY_X, 1.5, 0.045)
	if lower.contains("bell"):
		return _r(MOTION_SWAY_X, 2.4, 0.18)
	if lower.contains("sign"):
		return _r(MOTION_SWAY_X, 2.0, 0.07)
	if lower.contains("scale"):
		return _r(MOTION_SWAY_X, 1.8, 0.06)
	if lower.contains("pelt"):
		return _r(MOTION_SWAY_Z, 1.8, 0.04)
	if lower.contains("nets"):
		return _r(MOTION_SWAY_X, 1.4, 0.025)
	if lower.contains("scarecrow"):
		return _r(MOTION_SWAY_Z, 1.6, 0.035)
	if lower.contains("crop"):
		return _r(MOTION_SWAY_X, 1.5, 0.03)
	if lower.contains("ballista") or lower.contains("turret"):
		return _r(MOTION_SPIN_Y, 0.22, 0.0)
	if lower.contains("star"):
		return _r(MOTION_PULSE, 2.2, 0.07)
	if lower.contains("torch"):
		return _r(MOTION_PULSE, 7.0, 0.10)
	if lower.contains("firebowl") or lower.contains("brazier"):
		return _r(MOTION_PULSE, 6.0, 0.09)
	if lower.contains("forge") or lower.contains("furnace") or lower.contains("glow") or lower.contains("flame") or lower.contains("fire") or lower.contains("ember"):
		return _r(MOTION_PULSE, 6.0, 0.07)
	if lower.contains("lamp") or lower.contains("lantern"):
		return _r(MOTION_PULSE, 4.6, 0.10)
	if lower.contains("crystal"):
		return _r(MOTION_PULSE, 2.6, 0.10)
	if (lower.contains("ship") or lower.contains("boat") or lower.contains("hull")) and not lower.contains("house"):
		return _r(MOTION_BOB_Y, 1.2, 0.035)
	if lower.contains("horse"):
		return _r(MOTION_BOB_Y, 1.6, 0.012)
	if lower.contains("smoke") or lower.contains("steam"):
		return _r(MOTION_BOB_Y, 0.9, 0.05)
	return {}


static func _r(motion: StringName, speed: float, amplitude: float) -> Dictionary:
	return {"motion": motion, "speed": speed, "amplitude": amplitude}


static func _collect_nodes(node: Node, out: Array[Node3D]) -> void:
	for child: Node in node.get_children():
		if child is Node3D and is_ambient_node(child):
			out.append(child as Node3D)
		_collect_nodes(child, out)


static func _classify_children(root: Node3D, node: Node, xf: Transform3D, tagged: Dictionary) -> void:
	for child: Node in node.get_children():
		if not (child is Node3D) or child is MeshInstance3D:
			continue
		var c3: Node3D = child as Node3D
		var rule: Dictionary = rule_for(String(c3.name))
		if not rule.is_empty():
			tag_motion(c3, rule["motion"] as StringName, float(rule["speed"]), float(rule["amplitude"]))
			tagged[c3.get_instance_id()] = true
			continue
		_classify_children(root, c3, xf * c3.transform, tagged)


static func _find_group_by_name(root: Node3D, target_name: String) -> Node3D:
	for child: Node in root.get_children():
		if child is Node3D and child is not MeshInstance3D:
			if String(child.name) == target_name:
				return child as Node3D
			var nested: Node3D = _find_group_by_name(child as Node3D, target_name)
			if nested != null:
				return nested
	return null


static func _apply_spec_nodes(root: Node3D, spec: Dictionary, tagged: Dictionary) -> void:
	var nodes: Dictionary = spec.get("nodes", {}) as Dictionary
	for raw_name: Variant in nodes.keys():
		var node: Node3D = _find_group_by_name(root, String(raw_name))
		if node == null:
			continue
		var rule: Dictionary = nodes[raw_name] as Dictionary
		tag_motion(node, rule["motion"] as StringName, float(rule["speed"]), float(rule.get("amplitude", 0.0)), float(rule.get("phase", 0.0)))
		tagged[node.get_instance_id()] = true


static func _apply_spec_positions(root: Node3D, spec: Dictionary, key: StringName, meshes_only: bool, tagged: Dictionary) -> void:
	var entries: Array = spec.get(key, []) as Array
	if entries.is_empty():
		return
	var hits: Array = []
	_collect_by_position(root, Transform3D.IDENTITY, entries, meshes_only, tagged, hits)
	for pair: Variant in hits:
		var hit: Array = pair as Array
		var rule: Dictionary = hit[1] as Dictionary
		var c3: Node3D = hit[0] as Node3D
		tag_motion(c3, rule["motion"] as StringName, float(rule["speed"]), float(rule.get("amplitude", 0.0)), float(rule.get("phase", 0.0)))
		tagged[c3.get_instance_id()] = true


static func _collect_by_position(node: Node, xf: Transform3D, entries: Array, meshes_only: bool, tagged: Dictionary, hits: Array) -> void:
	for child: Node in node.get_children():
		if not (child is Node3D):
			continue
		var c3: Node3D = child as Node3D
		var child_xf: Transform3D = xf * c3.transform
		var is_mesh: bool = c3 is MeshInstance3D
		if not tagged.has(c3.get_instance_id()) and ((meshes_only and is_mesh) or (not meshes_only and not is_mesh)):
			for raw_entry: Variant in entries:
				var entry: Dictionary = raw_entry as Dictionary
				var target: Vector3 = entry["pos"] as Vector3
				var tol: float = float(entry.get("tol", 0.05))
				if child_xf.origin.distance_to(target) <= tol:
					hits.append([c3, entry])
					break
		if not is_mesh:
			_collect_by_position(c3, child_xf, entries, meshes_only, tagged, hits)


## Local-space AABB of every MeshInstance3D under [param root] (no tree needed).
static func local_model_bounds(root: Node3D) -> AABB:
	var acc: Array = [AABB(), false]
	if root != null and is_instance_valid(root):
		for child: Node in root.get_children():
			if child is Node3D:
				_merge_bounds(child as Node3D, (child as Node3D).transform, acc)
	return acc[0] as AABB


static func _merge_bounds(node: Node3D, xf: Transform3D, acc: Array) -> void:
	if node is MeshInstance3D:
		var box: AABB = xf * (node as MeshInstance3D).get_aabb()
		acc[0] = box if not bool(acc[1]) else (acc[0] as AABB).merge(box)
		acc[1] = true
	for child: Node in node.get_children():
		if child is Node3D:
			_merge_bounds(child as Node3D, xf * (child as Node3D).transform, acc)


static func _add_generic_fallback(root: Node3D) -> int:
	var bounds: AABB = local_model_bounds(root)
	var top := Vector3(bounds.position.x + bounds.size.x * 0.5, maxf(bounds.end.y, 0.5), bounds.position.z + bounds.size.z * 0.5)
	return _add_pennant(root, {"pos": top, "height": GENERIC_FALLBACK_HEIGHT, "cloth": GENERIC_FALLBACK_CLOTH})


static func _apply_decor(root: Node3D, spec: Dictionary) -> int:
	var count: int = 0
	for raw_entry: Variant in spec.get("decor", []) as Array:
		var d: Dictionary = raw_entry as Dictionary
		var pos: Vector3 = d.get("pos", Vector3.ZERO) as Vector3
		var scale: float = float(d.get("scale", 1.0))
		match StringName(d.get("kind", &"")):
			&"smoke":
				count += _add_smoke(root, pos, scale)
			&"flame":
				count += _add_flame(root, pos, scale)
			&"pennant":
				count += _add_pennant(root, d)
			&"lantern":
				count += _add_lantern(root, pos, float(d.get("drop", 0.18)), StringName(d.get("glow_mat", &"window_glow")), scale)
			&"bell":
				count += _add_bell(root, pos, scale)
			&"beacon":
				count += _add_beacon(root, pos, scale)
			&"crystal":
				count += _add_crystal(root, pos, scale)
	return count


# --- Additive primitive props (presentation-only, inside/near model bounds) ---

static func _add_smoke(root: Node3D, pos: Vector3, scale: float) -> int:
	var group := PlaceholderPalette.group(root, "AmbientSmoke", pos)
	var drift := Vector3(0.20, 0.0, -0.06)
	var puffs: int = 4
	for i: int in range(puffs):
		var t: float = float(i)
		var radius: float = (0.17 - 0.028 * t) * scale
		var offset := Vector3(drift.x * t * scale, (0.08 + 0.24 * t) * scale, drift.z * t * scale)
		var puff := PlaceholderPalette.sphere(group, &"smoke", radius, radius * 1.5, offset, Vector3(0.0, 24.0 * t, 0.0), 6, 3, "SmokePuff%d" % i)
		tag_motion(puff, MOTION_BOB_Y, 0.85 + 0.22 * t, (0.035 + 0.012 * t) * scale, 0.9 * t)
	return puffs


static func _add_flame(root: Node3D, pos: Vector3, scale: float) -> int:
	var group := PlaceholderPalette.group(root, "AmbientFlame", pos)
	PlaceholderPalette.prism(group, &"flame_red", Vector3(0.50, 0.60, 0.50) * scale, Vector3(0.0, 0.30 * scale, 0.0), Vector3.ZERO, 0.5, "FlameOuter")
	PlaceholderPalette.prism(group, &"flame_orange", Vector3(0.34, 0.70, 0.34) * scale, Vector3(0.03 * scale, 0.42 * scale, 0.0), Vector3(0.0, 22.0, 0.0), 0.5, "FlameMid")
	PlaceholderPalette.prism(group, &"flame_yellow", Vector3(0.20, 0.54, 0.20) * scale, Vector3(-0.02 * scale, 0.48 * scale, 0.0), Vector3(0.0, 40.0, 0.0), 0.5, "FlameCore")
	tag_motion(group, MOTION_PULSE, 8.5, 0.09, 0.0)
	var ember := PlaceholderPalette.sphere(group, &"flame_yellow", 0.045 * scale, 0.10 * scale, Vector3(0.10, 0.92, 0.04) * scale, Vector3.ZERO, 5, 2, "FlameEmber")
	tag_motion(ember, MOTION_BOB_Y, 2.3, 0.06 * scale, 0.4)
	return 2


static func _add_pennant(root: Node3D, spec: Dictionary) -> int:
	var pos: Vector3 = spec.get("pos", Vector3.ZERO) as Vector3
	var height: float = float(spec.get("height", GENERIC_FALLBACK_HEIGHT))
	var cloth: Vector2 = spec.get("cloth", GENERIC_FALLBACK_CLOTH) as Vector2
	var yaw: float = float(spec.get("yaw", 0.0))
	var group := PlaceholderPalette.group(root, "AmbientPennant", pos, Vector3(0.0, yaw, 0.0))
	PlaceholderPalette.box(group, &"wood_dark", Vector3(0.06, height, 0.06), Vector3(0.0, height * 0.5, 0.0), Vector3.ZERO, "PennantPole")
	PlaceholderPalette.sphere(group, &"gold_bright", 0.06, 0.12, Vector3(0.0, height + 0.05, 0.0), Vector3.ZERO, 6, 2, "PennantFinial")
	var pivot := PlaceholderPalette.group(group, "AmbientPennantCloth", Vector3(0.0, height - 0.04, 0.0))
	PlaceholderPalette.box(pivot, &"wood_dark", Vector3(cloth.x + 0.10, 0.045, 0.045), Vector3(cloth.x * 0.5, 0.0, 0.0), Vector3.ZERO, "PennantBar")
	PlaceholderPalette.box(pivot, &"crimson", Vector3(cloth.x, cloth.y, 0.04), Vector3(cloth.x * 0.5 + 0.03, -cloth.y * 0.5 - 0.02, 0.0), Vector3.ZERO, "PennantCloth")
	PlaceholderPalette.box(pivot, &"gold", Vector3(cloth.x + 0.04, 0.045, 0.05), Vector3(cloth.x * 0.5 + 0.03, -cloth.y - 0.03, 0.0), Vector3.ZERO, "PennantTrim")
	tag_motion(pivot, MOTION_SWAY_Z, 2.1, 0.16, 0.0)
	return 1


static func _add_lantern(root: Node3D, pos: Vector3, drop: float, glow_mat: StringName, scale: float) -> int:
	var group := PlaceholderPalette.group(root, "AmbientLantern", pos)
	PlaceholderPalette.cylinder(group, &"iron_dark", 0.016, 0.016, drop, Vector3(0.0, -drop * 0.5, 0.0), Vector3.ZERO, 5, "LanternChain")
	PlaceholderPalette.cylinder(group, &"iron_dark", 0.13 * scale, 0.16 * scale, 0.05 * scale, Vector3(0.0, -drop - 0.02 * scale, 0.0), Vector3.ZERO, 6, "LanternHood")
	var body := PlaceholderPalette.group(group, "AmbientLanternBody", Vector3(0.0, -drop - 0.20 * scale, 0.0))
	PlaceholderPalette.box(body, &"iron_dark", Vector3(0.26, 0.04, 0.26) * scale, Vector3(0.0, 0.15 * scale, 0.0), Vector3.ZERO, "LanternCap")
	PlaceholderPalette.box(body, &"gold_dark", Vector3(0.22, 0.04, 0.22) * scale, Vector3(0.0, -0.15 * scale, 0.0), Vector3.ZERO, "LanternBase")
	for sx: float in [-0.10, 0.10]:
		for sz: float in [-0.10, 0.10]:
			PlaceholderPalette.box(body, &"iron_dark", Vector3(0.028, 0.30, 0.028) * scale, Vector3(sx * scale, 0.0, sz * scale), Vector3.ZERO, "LanternPost")
	var glow := PlaceholderPalette.sphere(body, glow_mat, 0.105 * scale, 0.25 * scale, Vector3.ZERO, Vector3.ZERO, 6, 3, "LanternGlow")
	tag_motion(group, MOTION_SWAY_X, 1.7, 0.05, 0.0)
	tag_motion(glow, MOTION_PULSE, 5.2, 0.12, 0.0)
	return 2


static func _add_bell(root: Node3D, pos: Vector3, scale: float) -> int:
	var group := PlaceholderPalette.group(root, "AmbientBell", pos)
	PlaceholderPalette.box(group, &"wood_dark", Vector3(0.10, 0.16, 0.10) * scale, Vector3(0.0, -0.08 * scale, 0.0), Vector3.ZERO, "BellYoke")
	PlaceholderPalette.box(group, &"wood_dark", Vector3(0.50, 0.07, 0.09) * scale, Vector3(0.0, -0.18 * scale, 0.0), Vector3.ZERO, "BellBeam")
	var body := PlaceholderPalette.group(group, "AmbientBellBody", Vector3(0.0, -0.22 * scale, 0.0))
	PlaceholderPalette.cylinder(body, &"bronze", 0.10 * scale, 0.25 * scale, 0.34 * scale, Vector3(0.0, -0.17 * scale, 0.0), Vector3.ZERO, 8, "BellCone")
	PlaceholderPalette.sphere(body, &"gold_bright", 0.075 * scale, 0.14 * scale, Vector3(0.0, -0.39 * scale, 0.0), Vector3.ZERO, 6, 3, "BellClapper")
	tag_motion(group, MOTION_SWAY_X, 2.4, 0.16, 0.0)
	return 1


static func _add_beacon(root: Node3D, pos: Vector3, scale: float) -> int:
	var base := PlaceholderPalette.group(root, "AmbientBeacon", pos)
	PlaceholderPalette.cylinder(base, &"iron_dark", 0.34 * scale, 0.22 * scale, 0.32 * scale, Vector3(0.0, 0.16 * scale, 0.0), Vector3.ZERO, 8, "BeaconBowl")
	PlaceholderPalette.cylinder(base, &"gold_dark", 0.36 * scale, 0.36 * scale, 0.06 * scale, Vector3(0.0, 0.34 * scale, 0.0), Vector3.ZERO, 8, "BeaconRim")
	return _add_flame(base, Vector3(0.0, 0.32 * scale, 0.0), 0.95 * scale)


static func _add_crystal(root: Node3D, pos: Vector3, scale: float) -> int:
	var group := PlaceholderPalette.group(root, "AmbientCrystal", pos)
	var halo := PlaceholderPalette.group(group, "AmbientCrystalHalo")
	PlaceholderPalette.sphere(halo, &"rune_glow", 0.30 * scale, 0.74 * scale, Vector3.ZERO, Vector3(0.0, 30.0, 0.0), 6, 3, "CrystalHalo")
	PlaceholderPalette.sphere(group, &"holy_glow", 0.17 * scale, 0.58 * scale, Vector3.ZERO, Vector3(0.0, 30.0, 0.0), 6, 4, "CrystalCore")
	PlaceholderPalette.sphere(group, &"gold_bright", 0.07 * scale, 0.24 * scale, Vector3.ZERO, Vector3.ZERO, 5, 2, "CrystalHeart")
	PlaceholderPalette.sphere(group, &"rune_glow", 0.06 * scale, 0.16 * scale, Vector3(0.28 * scale, 0.10 * scale, 0.06 * scale), Vector3.ZERO, 5, 2, "CrystalShardA")
	PlaceholderPalette.sphere(group, &"rune_glow", 0.05 * scale, 0.14 * scale, Vector3(-0.25 * scale, -0.08 * scale, -0.10 * scale), Vector3.ZERO, 5, 2, "CrystalShardB")
	tag_motion(group, MOTION_BOB_Y, 1.5, 0.09, 0.0)
	tag_motion(halo, MOTION_PULSE, 2.6, 0.14, 0.0)
	return 2
